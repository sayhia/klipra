import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension ClipboardStore {
    // MARK: - Export / Import Backup

    func exportBackup(to url: URL) throws -> Int {
        let payload = KlipraBackupPayload(collections: collections, clips: clips)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        try data.write(to: url, options: [.atomic])
        return clips.count
    }

    func importBackup(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        let payload: KlipraBackupPayload
        if let decoded = try? isoDecoder.decode(KlipraBackupPayload.self, from: data) {
            payload = decoded
        } else {
            let fallbackDecoder = JSONDecoder()
            payload = try fallbackDecoder.decode(KlipraBackupPayload.self, from: data)
        }

        // Merge collections by ID atomically (deduplicating within payload as well)
        var updatedCollections = collections
        var seenColIDs = Set(updatedCollections.map(\.id))
        var collectionsChanged = false
        for col in payload.collections where seenColIDs.insert(col.id).inserted {
            updatedCollections.append(col)
            collectionsChanged = true
        }
        if collectionsChanged {
            collections = updatedCollections
            persistCollections()
        }

        // Merge clips by contentHash atomically (deduplicating against existing clips and within backup file)
        var updatedClips = clips
        var seenHashes = Set(updatedClips.map(\.contentHash))
        var seenIDs = Set(updatedClips.map(\.id))
        var importedCount = 0
        var importedIDs = Set<UUID>()
        var importedImageFiles = Set<String>()
        for var clip in payload.clips where !seenIDs.contains(clip.id) && seenHashes.insert(clip.contentHash).inserted {
            // Strip any path-traversal or invalid filenames from untrusted backup JSON before storing.
            clip.imageFilename = StorageManager.sanitizedMediaFilename(clip.imageFilename)
            clip.thumbnailFilename = StorageManager.sanitizedMediaFilename(clip.thumbnailFilename)
            seenIDs.insert(clip.id)
            importedIDs.insert(clip.id)
            if let file = clip.imageFilename { importedImageFiles.insert(file) }
            updatedClips.append(clip)
            importedCount += 1
        }
        if importedCount > 0 {
            updatedClips.sort { $0.lastUsedAt > $1.lastUsedAt }
            // Imported clips may match deleted ones still in the undo stack. Drop those entries so undo cannot
            // re-insert a duplicate, and so the undo stack's eviction cannot delete media an imported clip uses.
            recentlyDeleted.removeAll { entry in
                let drop = importedIDs.contains(entry.item.id)
                    || entry.item.imageFilename.map(importedImageFiles.contains) == true
                if drop { deletedBatchIDs.removeValue(forKey: entry.item.id) }
                return drop
            }
            clips = updatedClips
            persistClips()
            ensureValidSelection()
        }
        return importedCount
    }

    func presentExportBackupPanel() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Klipra-Backup.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let count = try exportBackup(to: url)
                showToast(tf(.toastExportSuccess, count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    func presentImportBackupPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let count = try importBackup(from: url)
                showToast(tf(.toastImportSuccess, count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

    private static let exportISOFormatter: ISO8601DateFormatter = {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime]
        return df
    }()

    /// Formats a list of clips into a clean, readable Markdown digest report.
    func buildMarkdownExport(for items: [ClipItem]) -> String {
        var lines: [String] = [
            "# Klipra Clipboard Export",
            "",
            "- Generated: \(Self.exportISOFormatter.string(from: Date()))",
            "- Total Clips: \(items.count)",
            ""
        ]

        for (index, item) in items.enumerated() {
            let title = item.displayTitle
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("---")
            lines.append("")
            lines.append("## \(index + 1). \(title.isEmpty ? "Clip" : title)")
            var meta: [String] = [
                "Type: `\(item.type.rawValue)`",
                "Source: \(item.sourceAppName ?? "Unknown")",
                "Saved: \(Self.exportISOFormatter.string(from: item.createdAt))"
            ]
            if item.isPinned { meta.append("Pinned") }
            if !item.tags.isEmpty {
                meta.append("Tags: " + item.tags.map { "#\($0)" }.joined(separator: " "))
            }
            lines.append("")
            lines.append("> " + meta.joined(separator: " · "))
            lines.append("")

            switch item.type {
            case .code:
                let code = item.textContent ?? ""
                let lang = Self.markdownFenceLanguage(for: SyntaxHighlighter.detectLanguage(code))
                let fence = Self.markdownFence(for: code)
                lines.append("\(fence)\(lang)")
                lines.append(code)
                lines.append(fence)
            case .svg:
                let svg = item.textContent ?? ""
                let fence = Self.markdownFence(for: svg)
                lines.append("\(fence)xml")
                lines.append(svg)
                lines.append(fence)
            case .link:
                let url = (item.textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let needsAngleBrackets = url.contains("(") || url.contains(")") || url.contains(" ")
                lines.append(needsAngleBrackets ? "[\(url)](<\(url)>)" : "[\(url)](\(url))")
            case .color:
                let hex = item.colorHex ?? item.textContent ?? ""
                lines.append("`\(hex)`")
            case .file:
                for path in (item.filePaths ?? []) {
                    lines.append("- `\(path)`")
                }
            case .image, .screenshot:
                if let res = item.resolutionText {
                    lines.append("*Image (\(res))*")
                }
                if let ocr = item.ocrText, !ocr.isEmpty {
                    let fence = Self.markdownFence(for: ocr)
                    lines.append("")
                    lines.append("**OCR Text:**")
                    lines.append("")
                    lines.append("\(fence)text")
                    lines.append(ocr)
                    lines.append(fence)
                }
            case .text:
                lines.append(item.textContent ?? "")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private static func markdownFence(for content: String) -> String {
        var longest = 0
        var current = 0
        for ch in content {
            if ch == "`" {
                current += 1
                if current > longest { longest = current }
            } else {
                current = 0
            }
        }
        return String(repeating: "`", count: max(3, longest + 1))
    }

    private static func markdownFenceLanguage(for detected: String) -> String {
        let lower = detected.lowercased()
        if lower == "html / xml" { return "html" }
        return lower.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "+#-")).inverted)
            .first(where: { !$0.isEmpty }) ?? ""
    }

    func exportFilteredClipsAsMarkdown() {
        let targets = filteredClips.isEmpty ? clips : filteredClips
        guard !targets.isEmpty else { return }
        let markdown = buildMarkdownExport(for: targets)
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Klipra-Clips.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        panel.allowsOtherFileTypes = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try markdown.write(to: url, atomically: true, encoding: .utf8)
                showToast(tf(.toastMarkdownExported, targets.count))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }


    static func sanitizedExportFilename(_ raw: String, strippingExtension: String? = nil, maxLength: Int = 48) -> String {
        var cleaned = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let ext = strippingExtension, !ext.isEmpty,
           let range = cleaned.range(of: ".\(ext)", options: [.caseInsensitive, .anchored, .backwards]) {
            cleaned = String(cleaned[..<range.lowerBound])
        }
        cleaned = String(cleaned.prefix(maxLength)).trimmingCharacters(in: Self.filenameTrimCharacters)
        return cleaned.isEmpty ? "Klipra" : cleaned
    }

    private static let codeFileExtensionMap: [String: String] = [
        "json": "json", "swift": "swift", "python": "py", "typescript": "ts",
        "javascript": "js", "html": "html", "html / xml": "html", "css": "css",
        "sql": "sql", "bash": "sh", "shell": "sh", "yaml": "yaml", "toml": "toml",
        "graphql": "graphql", "rust": "rs", "go": "go", "markdown": "md",
        "xml": "xml", "kotlin": "kt", "java": "java", "c++": "cpp", "c": "c",
        "ruby": "rb", "php": "php", "dockerfile": "Dockerfile"
    ]

    func exportSingleClipToFile(_ item: ClipItem) {
        if item.type == .image || item.type == .screenshot {
            saveImageToDisk(item)
            return
        }
        let exportText: String?
        if let text = item.textContent, !text.isEmpty {
            exportText = text
        } else if item.type == .color, let hex = item.colorHex, !hex.isEmpty {
            exportText = hex
        } else if item.type == .file, let paths = item.filePaths, !paths.isEmpty {
            exportText = paths.joined(separator: "\n")
        } else {
            exportText = nil
        }
        guard let text = exportText else { return }

        let ext: String
        switch item.type {
        case .svg:
            ext = "svg"
        case .code:
            let lang = SyntaxHighlighter.detectLanguage(text).lowercased()
            ext = Self.codeFileExtensionMap[lang] ?? "txt"
        default:
            ext = "txt"
        }

        let contentType: UTType = {
            if ext == "svg" { return .svg }
            if ext == "json" { return .json }
            return UTType(filenameExtension: ext) ?? .plainText
        }()

        let safeBase = Self.sanitizedExportFilename(item.displayTitle, strippingExtension: ext, maxLength: 40)
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        if ext == "Dockerfile" {
            panel.nameFieldStringValue = "Dockerfile"
            panel.allowedContentTypes = []
        } else {
            panel.nameFieldStringValue = "\(safeBase).\(ext)"
            panel.allowedContentTypes = contentType == .plainText ? [.plainText] : [contentType, .plainText]
        }
        panel.allowsOtherFileTypes = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try text.write(to: dest, atomically: true, encoding: .utf8)
                showToast(t(.toastClipExported))
            } catch {
                showToast(t(.toastBackupFailed))
            }
        }
    }

}
