import SwiftUI
import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Klipra

final class KlipraTests: XCTestCase {

    // MARK: - Color Parsing, WCAG Contrast, Harmony & Tailwind

    func testColorParserHexAndFormats() throws {
        let hex6 = ParsedColor.parse("#6366F1")
        XCTAssertNotNil(hex6)
        XCTAssertEqual(hex6?.hexString, "#6366F1")
        XCTAssertEqual(hex6?.rgbString, "rgb(99, 102, 241)")
        XCTAssertEqual(hex6?.cssVariableString, "--color-primary: #6366F1;")
        XCTAssertEqual(hex6?.nearestTailwindName, "indigo-500")
        XCTAssertEqual(hex6?.harmonyPalette.count, 4)

        let hex3 = ParsedColor.parse("#0f8")
        XCTAssertNotNil(hex3)
        XCTAssertEqual(hex3?.hexString, "#00FF88")

        let rgb = ParsedColor.parse("rgb(16, 185, 129)")
        XCTAssertNotNil(rgb)
        XCTAssertEqual(rgb?.hexString, "#10B981")
        XCTAssertEqual(rgb?.nearestTailwindName, "emerald-500")

        let hsl = ParsedColor.parse("hsl(0, 100%, 50%)")
        XCTAssertNotNil(hsl)
        XCTAssertEqual(hsl?.hexString, "#FF0000")

        XCTAssertNil(ParsedColor.parse("not a color"))
        XCTAssertNil(ParsedColor.parse("#GGGGGG"))

        // WCAG contrast & shade palette
        let black = try XCTUnwrap(ParsedColor.parse("#000000"))
        XCTAssertEqual(black.contrastAgainstWhite, 21.0, accuracy: 0.05)
        XCTAssertEqual(black.contrastAgainstBlack, 1.0, accuracy: 0.05)
        XCTAssertEqual(hex6?.shadePalette.count, 5)
        XCTAssertEqual(hex6?.shadePalette[2].hexString, "#6366F1")
    }

    // MARK: - Code Language Detection & Search Highlighting

    func testCodeLanguageDetectionAndSearchHighlight() {
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("{\"a\": 1}"), "JSON")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("SELECT * FROM clips"), "SQL")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("struct Foo: View { var body: some View { Text(\"Hi\") } }"), "Swift")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("def greet(name):\n    return name"), "Python")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("curl -s https://klipra.com"), "Shell")

        let highlighted = SyntaxHighlighter.highlightSearchMatches(in: "Hello Klipra World", query: "hello world")
        XCTAssertEqual(String(highlighted.characters), "Hello Klipra World")
    }

    // MARK: - Sensitive Secrets Detection & Masking

    func testSensitiveContentDetectionAndMasking() {
        XCTAssertTrue(SensitiveContentDetector.isLikelySecret("sk-proj-1234567890abcdefghijklmnop"))
        XCTAssertTrue(SensitiveContentDetector.isLikelySecret("ghp_1234567890abcdefghijklmnop"))
        XCTAssertTrue(SensitiveContentDetector.isLikelySecret("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"))
        XCTAssertTrue(SensitiveContentDetector.isLikelySecret("-----BEGIN RSA PRIVATE KEY-----\nMIIEpAIBAAKCAQEA\n-----END RSA PRIVATE KEY-----"))
        XCTAssertFalse(SensitiveContentDetector.isLikelySecret("https://klipra.com"))
        XCTAssertFalse(SensitiveContentDetector.isLikelySecret("Hello world normal sentence"))

        let masked = SensitiveContentDetector.maskedPreview(for: "sk-proj-1234567890abcd")
        XCTAssertTrue(masked.hasPrefix("sk-pro"))
        XCTAssertTrue(masked.hasSuffix("abcd"))
        XCTAssertTrue(masked.contains("••••"))
    }

    // MARK: - Smart Data Detectors (URL Cleaner, Timestamps, JWT, Base64, Markdown)

    func testSmartDataDetectorURLTimestampJWTBase64Markdown() throws {
        let dirtyURL = "https://klipra.com/download?id=42&utm_source=twitter&fbclid=xyz123"
        let cleaned = SmartDataDetector.stripTrackingParameters(from: dirtyURL)
        XCTAssertEqual(cleaned, "https://klipra.com/download?id=42")

        let cleanURL = "https://klipra.com/download?id=42"
        XCTAssertNil(SmartDataDetector.stripTrackingParameters(from: cleanURL))

        let params = SmartDataDetector.queryParameters(for: dirtyURL)
        XCTAssertEqual(params.count, 3)
        XCTAssertEqual(params.filter(\.isTrackingParam).count, 2)
        XCTAssertTrue(SmartDataDetector.domainAccentHex(for: "github.com").hasPrefix("#"))

        let secTS = try XCTUnwrap(SmartDataDetector.detectUnixTimestamp("1733731200"))
        XCTAssertFalse(secTS.isMilliseconds)
        XCTAssertEqual(secTS.iso8601UTC, "2024-12-09T08:00:00Z")

        let msTS = try XCTUnwrap(SmartDataDetector.detectUnixTimestamp("1733731200000"))
        XCTAssertTrue(msTS.isMilliseconds)
        XCTAssertEqual(msTS.iso8601UTC, "2024-12-09T08:00:00Z")
        XCTAssertNil(SmartDataDetector.detectUnixTimestamp("12345"))

        // JWT Decoding
        let sampleJWT = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyXzEiLCJleHAiOjE3MDAwMDAwMDB9.signature_here"
        let jwt = try XCTUnwrap(SmartDataDetector.decodeJWT(sampleJWT))
        XCTAssertEqual(jwt.algorithm, "HS256")
        XCTAssertEqual(jwt.subject, "user_1")
        XCTAssertTrue(jwt.isExpired)

        // Base64 Text Decoding
        let b64 = Data("Hello Klipra Base64!".utf8).base64EncodedString()
        XCTAssertEqual(SmartDataDetector.decodeBase64Text(b64), "Hello Klipra Base64!")
        XCTAssertNil(SmartDataDetector.decodeBase64Text("not base64"))

        // Markdown Detection
        XCTAssertTrue(SmartDataDetector.looksLikeMarkdown("# Title\n\n**Bold** item\n- Item 1"))
        XCTAssertFalse(SmartDataDetector.looksLikeMarkdown("Simple plain sentence."))
    }

    // MARK: - Content Classification

    func testContentClassification() {
        XCTAssertEqual(ContentClassifier.classifyText("https://klipra.com/docs").type, .link)
        XCTAssertEqual(ContentClassifier.classifyText("#EC4899").type, .color)
        XCTAssertEqual(ContentClassifier.classifyText("#EC4899").normalizedColorHex, "#EC4899")
        XCTAssertEqual(ContentClassifier.classifyText("rgb(255, 87, 51)").type, .color)

        let svg = "<svg viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"10\"/></svg>"
        XCTAssertEqual(ContentClassifier.classifyText(svg).type, .svg)

        let swiftCode = """
        struct Demo: View {
            var body: some View {
                Text("Hello")
            }
        }
        """
        XCTAssertEqual(ContentClassifier.classifyText(swiftCode).type, .code)

        let plainText = "Remember to pick up groceries on the way home."
        XCTAssertEqual(ContentClassifier.classifyText(plainText).type, .text)
    }

    // MARK: - 4-Language Localization Coverage & Placeholder Parity

    func testLocalizationCoverageAndPlaceholderParityAcrossAllLanguages() {
        let concreteLanguages: [AppLanguage] = [.en, .zhHans, .zhHant, .ja]
        let placeholderRegex = try! NSRegularExpression(pattern: "%[@d]|%\\d+\\$[@d]", options: [])

        func placeholders(in text: String) -> [String] {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            return placeholderRegex.matches(in: text, options: [], range: range).compactMap {
                Range($0.range, in: text).map { String(text[$0]) }
            }
        }

        for key in L10nKey.allCases {
            let enValue = L10n.string(key, language: .en)
            XCTAssertFalse(enValue.isEmpty, "Missing English translation for \(key.rawValue)")
            let expectedPlaceholders = placeholders(in: enValue)

            for lang in concreteLanguages {
                let value = L10n.string(key, language: lang)
                XCTAssertFalse(value.isEmpty, "Missing translation for \(key.rawValue) in \(lang.rawValue)")
                XCTAssertEqual(
                    placeholders(in: value),
                    expectedPlaceholders,
                    "Format placeholder mismatch for \(key.rawValue) in \(lang.rawValue): \(value)"
                )
            }
        }

        XCTAssertEqual(L10n.string(.settings, language: .en), "Settings")
        XCTAssertEqual(L10n.string(.settings, language: .zhHans), "偏好设置")
        XCTAssertEqual(L10n.string(.settings, language: .zhHant), "偏好設定")
        XCTAssertEqual(L10n.string(.settings, language: .ja), "設定")
    }

    // MARK: - All 16 Text Transforms

    func testAllTextTransformers() {
        XCTAssertEqual(TextTransformer.transform("hello", kind: .uppercase), "HELLO")
        XCTAssertEqual(TextTransformer.transform("HELLO", kind: .lowercase), "hello")
        XCTAssertEqual(TextTransformer.transform("hello world", kind: .titleCase), "Hello World")
        XCTAssertEqual(TextTransformer.transform("hello_world_test", kind: .camelCase), "helloWorldTest")
        XCTAssertEqual(TextTransformer.transform("helloWorldTest", kind: .snakeCase), "hello_world_test")
        XCTAssertEqual(TextTransformer.transform("helloWorldTest", kind: .kebabCase), "hello-world-test")
        XCTAssertEqual(TextTransformer.transform("  hi \n ", kind: .trim), "hi")
        XCTAssertEqual(TextTransformer.transform("line1\n  line2\n\nline3", kind: .singleLine), "line1 line2 line3")
        XCTAssertEqual(TextTransformer.transform("b\na\nc", kind: .sortLines), "a\nb\nc")
        XCTAssertEqual(TextTransformer.transform("a\nb\na\nc", kind: .deduplicateLines), "a\nb\nc")

        let pretty = TextTransformer.transform("{\"b\":2,\"a\":1}", kind: .prettyJSON)
        XCTAssertNotNil(pretty)
        XCTAssertTrue(pretty?.contains("\n") == true)
        XCTAssertEqual(TextTransformer.transform("{\n  \"a\": 1\n}", kind: .minifyJSON), "{\"a\":1}")
        XCTAssertNil(TextTransformer.transform("not json", kind: .prettyJSON))

        XCTAssertEqual(TextTransformer.transform("hello world", kind: .urlEncode), "hello%20world")
        XCTAssertEqual(TextTransformer.transform("hello%20world", kind: .urlDecode), "hello world")
        let encoded = TextTransformer.transform("klipra", kind: .base64Encode)
        XCTAssertEqual(encoded, "a2xpcHJh")
        XCTAssertEqual(TextTransformer.transform("a2xpcHJh", kind: .base64Decode), "klipra")
    }

    // MARK: - Dynamic Snippet Templates

    func testSnippetTemplateEngine() {
        let fixedDate = Date(timeIntervalSince1970: 1_733_731_200) // 2024-12-09T08:00:00Z
        let template = "Date: {{date}} | ISO: {{iso}} | ID: {{uuid}}"
        XCTAssertTrue(SnippetTemplateEngine.containsTemplate(template))
        XCTAssertFalse(SnippetTemplateEngine.containsTemplate("Plain text"))

        let expanded = SnippetTemplateEngine.expand(template, now: fixedDate, uuidProvider: { "FIXED-UUID" })
        XCTAssertTrue(expanded.contains("2024-12-09"))
        XCTAssertTrue(expanded.contains("2024-12-09T08:00:00Z"))
        XCTAssertTrue(expanded.contains("FIXED-UUID"))
        XCTAssertFalse(expanded.contains("{{"))
    }

    // MARK: - Structured Search Query Parser

    func testStructuredSearchQueryParser() {
        let q = ParsedSearchQuery.parse("type:code app:xcode is:pinned #swift button")
        XCTAssertEqual(q.requiredType, .code)
        XCTAssertEqual(q.requiredAppFragment, "xcode")
        XCTAssertTrue(q.requirePinned)
        XCTAssertEqual(q.requiredTags, ["swift"])
        XCTAssertEqual(q.freeTextTokens, ["button"])

        let matchingClip = ClipItem(
            type: .code,
            textContent: "Button(\"Tap\") {}",
            sourceAppName: "Xcode",
            isPinned: true,
            tags: ["swift", "ui"],
            contentHash: "h1"
        )
        let nonMatchingClip = ClipItem(
            type: .text,
            textContent: "Button",
            sourceAppName: "Notes",
            isPinned: false,
            contentHash: "h2"
        )
        XCTAssertTrue(q.matches(matchingClip))
        XCTAssertFalse(q.matches(nonMatchingClip))
    }

    // MARK: - Backwards-Compatible Settings Decoding

    func testSettingsDecodingBackwardsCompatibility() throws {
        let legacyJSON = """
        {
          "historyLimit": 250,
          "directPasteEnabled": false
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.historyLimit, 250)
        XCTAssertEqual(decoded.directPasteEnabled, false)
        XCTAssertEqual(decoded.language, .system)
        XCTAssertEqual(decoded.appearance, .system)
        XCTAssertEqual(decoded.cardDensity, .comfortable)
        XCTAssertEqual(decoded.timelineHotkey, .ctrlCmdV)
        XCTAssertEqual(decoded.notchHotkey, .ctrlCmdN)
        XCTAssertEqual(decoded.secretAutoExpireMinutes, 0)
        XCTAssertEqual(decoded.pinToTopFirst, false)
        XCTAssertEqual(decoded.showInDock, true)
    }

    // MARK: - Media Utilities (QR Code, Data URI, 1x Resize, JPEG, Dominant Palette)

    func testMediaUtilitiesQRDataURIResizeAndPalette() throws {
        let qr = MediaUtilities.generateQRCode(from: "https://klipra.com", dimension: 180)
        XCTAssertNotNil(qr)
        XCTAssertEqual(qr?.size.width, 180)

        let qrPNG = try XCTUnwrap(MediaUtilities.generateExportableQRCodePNG(from: "https://klipra.com", pixelSize: 320))
        XCTAssertGreaterThan(qrPNG.count, 100)
        XCTAssertNil(MediaUtilities.generateQRCode(from: "   "))

        // Write a real 2-color PNG to test 1x resize, JPEG export, and dominant palette extraction
        let tempPNG = FileManager.default.temporaryDirectory.appendingPathComponent("klipra_palette_\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tempPNG) }

        let img = NSImage(size: NSSize(width: 100, height: 100))
        img.lockFocus()
        NSColor(srgbRed: 0.39, green: 0.40, blue: 0.95, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 50, height: 100)).fill()
        NSColor(srgbRed: 0.06, green: 0.72, blue: 0.50, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 50, y: 0, width: 50, height: 100)).fill()
        img.unlockFocus()

        let sourceBitmap = try XCTUnwrap(img.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let expectedHalfWidth = max(1, Int((Double(sourceBitmap.pixelsWide) * 0.5).rounded()))
        let scaled = try XCTUnwrap(MediaUtilities.resizedImage(img, scale: 0.5))
        XCTAssertEqual(Int(scaled.size.width), expectedHalfWidth)
        let jpeg = try XCTUnwrap(MediaUtilities.jpegData(from: img, quality: 0.8))
        XCTAssertGreaterThan(jpeg.count, 100)

        if let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try png.write(to: tempPNG)
            let palette = MediaUtilities.extractDominantColors(from: tempPNG, maxColors: 5)
            XCTAssertGreaterThanOrEqual(palette.count, 2)
        }

        let svg = "<svg viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></svg>"
        let payload = try XCTUnwrap(MediaUtilities.svgDataURIPayload(from: svg))
        XCTAssertEqual(payload.mimeType, "image/svg+xml")
        XCTAssertTrue(payload.formatted(as: .dataURI, title: "Badge").hasPrefix("data:image/svg+xml;base64,"))
        XCTAssertTrue(payload.formatted(as: .htmlImg, title: "Badge").hasPrefix("<img src=\"data:image/svg+xml;base64,"))
        XCTAssertTrue(payload.formatted(as: .cssURL, title: "Badge").hasPrefix("background-image: url(\"data:image/svg+xml;base64,"))
        XCTAssertTrue(payload.formatted(as: .markdown, title: "Badge").hasPrefix("![Badge](data:image/svg+xml;base64,"))
        XCTAssertEqual(payload.formatted(as: .rawBase64, title: "Badge"), payload.rawBase64)
        XCTAssertLessThanOrEqual(payload.previewSnippet(for: .dataURI, title: "Badge", maxLength: 60).count, 66)
    }

    // MARK: - Store Full Lifecycle, Tags, Secret Expiry, Queue, Multi-Select & 500-Clip Stress Test

    @MainActor
    func testClipboardStoreOperationsAndPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraTest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = StorageManager(baseDirectory: tempDir)
        let store = ClipboardStore(storage: storage, startMonitors: false)

        let c1 = store.addTextClip("#10B981", sourceAppName: "Figma")
        let c2 = store.addTextClip("https://apple.com", sourceAppName: "Safari")
        XCTAssertEqual(store.clips.count, 2)
        XCTAssertEqual(store.clips[0].id, c2.id)
        XCTAssertEqual(c1.type, .color)
        XCTAssertEqual(c2.type, .link)

        // Deduplication bumps clip to top and increments copyCount
        let duplicate = store.addTextClip("#10B981", sourceAppName: "Figma")
        XCTAssertEqual(store.clips.count, 2)
        XCTAssertEqual(store.clips[0].id, c1.id)
        XCTAssertEqual(duplicate.copyCount, 2)

        // Tags & structured search
        store.addTag("#DesignSystem", to: c1.id)
        XCTAssertTrue(store.clips.first(where: { $0.id == c1.id })?.tags.contains("designsystem") == true)
        store.searchQuery = "#designsystem"
        XCTAssertEqual(store.filteredClips.count, 1)
        store.searchQuery = ""

        // Source app filtering
        XCTAssertEqual(Set(store.availableSourceApps), Set(["Figma", "Safari"]))
        store.selectedSourceApp = "Safari"
        XCTAssertEqual(store.filteredClips.count, 1)
        XCTAssertEqual(store.filteredClips.first?.id, c2.id)
        store.selectedSourceApp = nil

        // Most Used sorting & Pin-First
        store.sortOrder = .mostUsed
        XCTAssertEqual(store.filteredClips.first?.id, c1.id)
        store.sortOrder = .recent

        store.togglePin(c1)
        store.settings.pinToTopFirst = true
        let cNew = store.addTextClip("Brand new unpinned note", sourceAppName: "Notes")
        XCTAssertEqual(store.filteredClips.first?.id, c1.id)
        store.deleteClip(cNew)
        store.recentlyDeleted.removeAll()
        store.settings.pinToTopFirst = false

        // Secret auto-expiration sweep
        let secretClip = store.addTextClip("sk-proj-1234567890abcdefghijklmnop", sourceAppName: "Terminal")
        if let idx = store.clips.firstIndex(where: { $0.id == secretClip.id }) {
            store.clips[idx].lastUsedAt = Date().addingTimeInterval(-900) // 15 min ago
        }
        store.settings.secretAutoExpireMinutes = 5
        XCTAssertEqual(store.sweepExpiredSecrets(), 1)
        XCTAssertNil(store.clips.first(where: { $0.id == secretClip.id }))
        store.settings.secretAutoExpireMinutes = 0

        // Multi-token + structured search
        store.activeFilter = .all
        store.searchQuery = "app:safari apple"
        XCTAssertEqual(store.filteredClips.count, 1)
        XCTAssertEqual(store.filteredClips.first?.id, c2.id)
        store.searchQuery = ""

        // Collections: create, edit, drag-add
        store.createCollection(name: "Brand", icon: "star.fill", accentHex: "#F59E0B")
        let brandID = try XCTUnwrap(store.collections.last?.id)
        store.updateCollection(id: brandID, name: "Brand Kit", icon: "sparkles", accentHex: "#EC4899")
        XCTAssertEqual(store.collections.first(where: { $0.id == brandID })?.name, "Brand Kit")
        store.addClip(c1.id, toCollection: brandID)
        store.activeFilter = .collection(brandID)
        XCTAssertEqual(store.filteredClips.count, 1)

        // Orphaned media pruning
        let orphanFile = storage.mediaDirectory.appendingPathComponent("orphan_test.png")
        try Data([0x01, 0x02]).write(to: orphanFile)
        XCTAssertEqual(store.pruneOrphanedMediaFiles(), 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphanFile.path))

        // Export & Import backup roundtrip
        let backupURL = tempDir.appendingPathComponent("backup.json")
        let exportedCount = try store.exportBackup(to: backupURL)
        XCTAssertEqual(exportedCount, 2)

        let freshDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraImport_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: freshDir) }
        let freshStore = ClipboardStore(storage: StorageManager(baseDirectory: freshDir), startMonitors: false)
        let importedCount = try freshStore.importBackup(from: backupURL)
        XCTAssertEqual(importedCount, 2)
        XCTAssertEqual(freshStore.clips.count, 2)
        XCTAssertTrue(freshStore.collections.contains(where: { $0.name == "Brand Kit" }))

        // Reload from disk to verify persistence
        let reloadedStore = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        XCTAssertEqual(reloadedStore.clips.count, 2)
        XCTAssertTrue(reloadedStore.clips.first(where: { $0.id == c1.id })?.isPinned == true)
        XCTAssertTrue(reloadedStore.collections.contains(where: { $0.name == "Brand Kit" }))

        // NotchShelfModel navigation
        let notchModel = NotchShelfModel()
        notchModel.ensureValidSelection(from: store)
        XCTAssertEqual(notchModel.selectedItemID, store.clips[0].id)
        notchModel.moveSelection(by: 1, in: store)
        XCTAssertEqual(notchModel.selectedItemID, store.clips[1].id)
        notchModel.moveSelection(by: -1, in: store)
        XCTAssertEqual(notchModel.selectedItemID, store.clips[0].id)

        // Undo delete
        store.resetAllFilters()
        let deletedTarget = store.clips[0]
        store.deleteClip(deletedTarget)
        XCTAssertEqual(store.clips.count, 1)
        XCTAssertTrue(store.canUndoDelete)
        XCTAssertTrue(store.undoLastDelete())
        XCTAssertEqual(store.clips.count, 2)
        XCTAssertEqual(store.clips[0].id, deletedTarget.id)

        // Duplicate clip
        store.duplicateClip(c1)
        XCTAssertEqual(store.clips.count, 3)

        // Paste Queue (manual + recording + duplicate re-copy + reorder + promote + reverse + skip + pause + ⌘V advance)
        store.toggleInPasteQueue(c1)
        XCTAssertEqual(store.queuePosition(for: c1.id), 1)
        store.toggleQueueRecording()
        _ = store.addTextClip("https://apple.com", sourceAppName: "Safari")
        XCTAssertEqual(store.queuePosition(for: c2.id), 2)
        let c3 = store.addTextClip("Queue auto item", sourceAppName: "Notes")
        XCTAssertEqual(store.queuePosition(for: c3.id), 3)
        XCTAssertEqual(store.queuedClips.map(\.id), [c1.id, c2.id, c3.id])

        store.moveQueuedItem(at: 2, by: -1)
        XCTAssertEqual(store.queuedClips.map(\.id), [c1.id, c3.id, c2.id])
        store.promoteQueuedItemToFront(c2.id)
        XCTAssertEqual(store.queuedClips.map(\.id), [c2.id, c1.id, c3.id])
        store.reversePasteQueue()
        XCTAssertEqual(store.queuedClips.map(\.id), [c3.id, c1.id, c2.id])
        store.skipNextQueuedItem()
        XCTAssertEqual(store.queuedClips.map(\.id), [c1.id, c2.id])

        store.toggleQueuePause()
        XCTAssertTrue(store.isQueuePaused)
        store.toggleQueuePause()
        XCTAssertFalse(store.isQueuePaused)

        XCTAssertTrue(store.advanceQueueAfterExternalPaste())
        XCTAssertEqual(store.queuedClips.map(\.id), [c2.id])
        XCTAssertTrue(store.advanceQueueAfterExternalPaste())
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
        XCTAssertFalse(store.isQueueRecording)

        // Multi-Select & Batch Operations
        store.selectAllFiltered()
        XCTAssertTrue(store.hasMultiSelection)
        store.pinAllMultiSelected()
        XCTAssertTrue(store.clips.allSatisfy(\.isPinned))

        // Insights check
        XCTAssertGreaterThanOrEqual(store.totalCopyInteractions, store.clips.count)
        XCTAssertFalse(store.topSourceAppsBreakdown.isEmpty)
    }

    @MainActor
    func testLargeHistorySearchPerformance() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPerf_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        store.settings.historyLimit = 0
        for i in 0..<500 {
            let item = ClipItem(
                type: i.isMultiple(of: 5) ? .code : .text,
                textContent: "Sample clipboard item #\(i) with swift macos klipra keyword",
                sourceAppName: i.isMultiple(of: 2) ? "Xcode" : "Safari",
                contentHash: "perf_\(i)"
            )
            store.clips.append(item)
        }

        let start = CFAbsoluteTimeGetCurrent()
        store.searchQuery = "type:code app:xcode #490"
        let results = store.filteredClips
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertEqual(results.count, 1)
        XCTAssertLessThan(elapsed, 0.25, "Structured search over 500 clips should be near-instant")
    }

    // MARK: - Phase 2 Tests: Entity Extractors, Expanded Templates/Languages, Cache & 7-Day Insights

    func testSmartEntityExtractorsURLsEmailsHexColors() {
        let sample = """
        Visit https://klipra.com/docs and https://apple.com/macos, or https://klipra.com/docs again.
        Contact hello@klipra.dev or support@example.org (duplicate: HELLO@klipra.dev).
        Brand colors: #6366f1, #10B981, #FFF, and #6366F1.
        """
        let urls = SmartDataDetector.extractURLs(from: sample)
        XCTAssertEqual(urls, ["https://klipra.com/docs", "https://apple.com/macos"])

        let emails = SmartDataDetector.extractEmails(from: sample)
        XCTAssertEqual(emails, ["hello@klipra.dev", "support@example.org"])

        let colors = SmartDataDetector.extractHexColors(from: sample)
        XCTAssertEqual(colors, ["#6366F1", "#10B981", "#FFF"])
    }

    func testExpandedSnippetTemplatesCodeLanguagesAndNativeColorFormats() throws {
        let fixedDate = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01 00:00:00 UTC
        let expanded = SnippetTemplateEngine.expand("Y={{year}} M={{month}} D={{day}} TS={{timestamp}}", now: fixedDate)
        XCTAssertTrue(expanded.contains("TS=1735689600"))
        XCTAssertFalse(expanded.contains("{{year}}"))
        XCTAssertFalse(expanded.contains("{{month}}"))
        XCTAssertFalse(expanded.contains("{{day}}"))

        XCTAssertEqual(SyntaxHighlighter.detectLanguage("fn main() { let mut x = 1; }"), "Rust")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage(".card { display: flex; background: #000; }"), "CSS")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("---\nname: klipra\nitems:\n- one"), "YAML")

        let parsed = try XCTUnwrap(ParsedColor.parse("#6366F1"))
        XCTAssertTrue(parsed.nsColorString.hasPrefix("NSColor(srgbRed:"))
        XCTAssertTrue(parsed.uiColorString.hasPrefix("UIColor(red:"))
    }

    func testStorageThumbnailCacheAndDiskUsageCalculation() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraCache_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = StorageManager(baseDirectory: tempDir)
        let img = NSImage(size: NSSize(width: 64, height: 64))
        img.lockFocus()
        NSColor.systemIndigo.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 64, height: 64)).fill()
        img.unlockFocus()

        let id = UUID()
        let saved = try XCTUnwrap(storage.saveImage(img, id: id))
        let item = ClipItem(
            id: id,
            type: .image,
            imageFilename: saved.imageFilename,
            thumbnailFilename: saved.thumbnailFilename,
            imageWidth: saved.width,
            imageHeight: saved.height,
            contentHash: "cache_test"
        )

        // Pre-warmed cache hit immediately returns an image
        XCTAssertNotNil(storage.loadThumbnail(item: item))
        XCTAssertGreaterThan(storage.totalStorageSizeBytes(), 0)
        XCTAssertNotNil(MediaUtilities.formattedFileSize(at: storage.imageURL(for: saved.imageFilename)))

        // Async disk size calculation matches sync total
        let exp = expectation(description: "Async storage size calculation")
        storage.calculateTotalStorageSizeAsync { bytes in
            XCTAssertGreaterThan(bytes, 0)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 2.0)

        storage.clearImageCaches()
        XCTAssertNotNil(storage.loadThumbnail(item: item))
    }

    @MainActor
    func testLast7DaysActivityAndQueueMergeCopy() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraInsights_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let c1 = store.addTextClip("First queued line", sourceAppName: "Notes")
        let c2 = store.addTextClip("Second queued line", sourceAppName: "Notes")

        let days = store.last7DaysActivityBreakdown
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.last?.isToday, true)
        XCTAssertGreaterThanOrEqual(days.last?.count ?? 0, 2)

        store.toggleInPasteQueue(c1)
        store.toggleInPasteQueue(c2)
        XCTAssertTrue(store.copyAllRemainingQueuedItemsMerged())
    }

    // MARK: - Phase 3 Tests: Cron/IP/UUID, 4 New Transforms, Image Ops, CMYK, MD Export & Guards

    func testCronIPAndUUIDDetectors() {
        // IPv4 & IPv6
        XCTAssertEqual(SmartDataDetector.detectIPAddress("192.168.1.42"), "192.168.1.42")
        XCTAssertEqual(SmartDataDetector.detectIPAddress("2001:0db8:85a3::8a2e:0370:7334"), "2001:0db8:85a3::8a2e:0370:7334")
        XCTAssertNil(SmartDataDetector.detectIPAddress("999.168.1.1"))
        XCTAssertNil(SmartDataDetector.detectIPAddress("not-an-ip"))

        // UUID
        XCTAssertEqual(
            SmartDataDetector.detectUUID("550e8400-e29b-41d4-a716-446655440000"),
            "550e8400-e29b-41d4-a716-446655440000"
        )
        XCTAssertNil(SmartDataDetector.detectUUID("550e8400-invalid"))

        // Cron expressions across languages
        XCTAssertNotNil(SmartDataDetector.describeCronExpression("* * * * *", language: .en))
        XCTAssertNotNil(SmartDataDetector.describeCronExpression("*/15 * * * *", language: .zhHans))
        XCTAssertNotNil(SmartDataDetector.describeCronExpression("0 9 * * 1-5", language: .zhHant))
        XCTAssertNotNil(SmartDataDetector.describeCronExpression("0 0 * * *", language: .ja))
        XCTAssertNotNil(SmartDataDetector.describeCronExpression("30 8 1 * *", language: .en))
        XCTAssertNil(SmartDataDetector.describeCronExpression("hello world", language: .en))
        XCTAssertNil(SmartDataDetector.describeCronExpression("99 99 * * *", language: .en))
    }

    func testPhase3TextTransformsStripMarkdownEscapeUnescapeSlugify() {
        XCTAssertGreaterThanOrEqual(TextTransformKind.allCases.count, 20)

        let md = "# Hello **Klipra**!\nCheck [docs](https://klipra.app) & `code`."
        let stripped = TextTransformer.transform(md, kind: .stripMarkdown)
        XCTAssertEqual(stripped, "Hello Klipra!\nCheck docs & code.")

        let raw = "Line 1\n\"Quoted\" \\ path"
        let escaped = TextTransformer.transform(raw, kind: .escapeJSON)
        XCTAssertEqual(escaped, "\"Line 1\\n\\\"Quoted\\\" \\\\ path\"")
        let unescaped = TextTransformer.transform(escaped ?? "", kind: .unescapeJSON)
        XCTAssertEqual(unescaped, raw)

        let slug = TextTransformer.transform("  Hello, Klipra 2.0 — macOS Clipboard!  ", kind: .slugify)
        XCTAssertEqual(slug, "hello-klipra-2-0-macos-clipboard")
    }

    func testImageRotate90GrayscaleAndCMYKColor() throws {
        // Non-square 80x40 image to prove 90-degree rotation swaps pixel dimensions regardless of Retina scale
        let img = NSImage(size: NSSize(width: 80, height: 40))
        img.lockFocus()
        NSColor.systemRed.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 80, height: 40)).fill()
        img.unlockFocus()

        let srcBitmap = try XCTUnwrap(img.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) })
        let origW = srcBitmap.pixelsWide
        let origH = srcBitmap.pixelsHigh
        XCTAssertEqual(origW, origH * 2)

        let rotated = try XCTUnwrap(MediaUtilities.rotatedImage90Clockwise(img))
        XCTAssertEqual(Int(rotated.size.width), origH)
        XCTAssertEqual(Int(rotated.size.height), origW)

        let gray = try XCTUnwrap(MediaUtilities.grayscaleImage(img))
        XCTAssertEqual(Int(gray.size.width), origW)
        XCTAssertEqual(Int(gray.size.height), origH)

        // CMYK accuracy
        let black = try XCTUnwrap(ParsedColor.parse("#000000"))
        XCTAssertEqual(black.cmykString, "cmyk(0%, 0%, 0%, 100%)")
        let white = try XCTUnwrap(ParsedColor.parse("#FFFFFF"))
        XCTAssertEqual(white.cmykString, "cmyk(0%, 0%, 0%, 0%)")
        let red = try XCTUnwrap(ParsedColor.parse("#FF0000"))
        XCTAssertEqual(red.cmykString, "cmyk(0%, 100%, 100%, 0%)")
    }

    @MainActor
    func testMarkdownBatchExportAndBackupDeduplication() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPhase3Backup_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        _ = store.addTextClip("https://klipra.app", sourceAppName: "Safari")
        let c2 = store.addTextClip("#6366F1", sourceAppName: "Figma")
        store.addTag("brand", to: c2.id)

        let md = store.buildMarkdownExport(for: store.clips)
        XCTAssertTrue(md.contains("# Klipra Clipboard Export"))
        XCTAssertTrue(md.contains("[https://klipra.app](https://klipra.app)"))
        XCTAssertTrue(md.contains("`#6366F1`"))
        XCTAssertTrue(md.contains("#brand"))

        // Legacy backup JSON missing version/exportedAt + non-ISO8601 numeric dates + duplicate contentHash inside file
        let dupItem = ClipItem(
            type: .text,
            textContent: "Imported unique clip",
            contentHash: "phase3_dup_hash"
        )
        let legacyJSON = try JSONEncoder().encode([
            "clips": [dupItem, dupItem]
        ])
        let backupURL = tempDir.appendingPathComponent("legacy_backup.json")
        try legacyJSON.write(to: backupURL)

        let importedFirst = try store.importBackup(from: backupURL)
        XCTAssertEqual(importedFirst, 1, "Duplicate hashes inside the backup payload must be deduplicated")
        let importedSecond = try store.importBackup(from: backupURL)
        XCTAssertEqual(importedSecond, 0, "Re-importing the same backup must not create duplicates")
    }

    @MainActor
    func testOversizedTextGuardNormalizedSearchAndOCRCleanup() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPhase3Guard_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)

        // Oversized text guard
        let hugeText = String(repeating: "A", count: ClipboardStore.maxPersistedTextLength + 1_234)
        let saved = store.addTextClip(hugeText, sourceAppName: "Terminal")
        XCTAssertEqual(saved.textContent?.count, ClipboardStore.maxPersistedTextLength)
        XCTAssertEqual(saved.characterCount, ClipboardStore.maxPersistedTextLength)

        // Search history whitespace normalization & case-insensitive dedup
        store.recordSearchQuery("   swift   clipboard  ")
        store.recordSearchQuery("SWIFT CLIPBOARD")
        XCTAssertEqual(store.recentSearches, ["SWIFT CLIPBOARD"])

        // OCR line cleanup
        let cleaned = OCRService.cleanRecognizedLines(["  Hello World  ", "", "   ", "", "Line Two   ", ""])
        XCTAssertEqual(cleaned, "Hello World\n\nLine Two")
        XCTAssertNil(OCRService.cleanRecognizedLines(["   ", "\t"]))
    }

    // MARK: - Phase 4 Tests: Advanced Search, Safe Math/cURL, 24 Transforms, Flip/SVG, OKLCH & Dedup

    func testAdvancedSearchQueryPhrasesNegationAndDateFilters() {
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: now))!.addingTimeInterval(3600)
        let twoWeeksAgo = Calendar.current.date(byAdding: .day, value: -14, to: now)!

        let todayClip = ClipItem(
            type: .text,
            textContent: "Klipra release notes for macOS Sonoma",
            sourceAppName: "Notes",
            lastUsedAt: now,
            tags: ["release"],
            contentHash: "adv_1"
        )
        let debugClip = ClipItem(
            type: .code,
            textContent: "Klipra release debug verbose output",
            sourceAppName: "Xcode",
            lastUsedAt: yesterday,
            contentHash: "adv_2"
        )
        let oldSecretClip = ClipItem(
            type: .text,
            textContent: "ghp_1234567890abcdefghijklmnopqrstuvwxyzABCD",
            sourceAppName: "Terminal",
            lastUsedAt: twoWeeksAgo,
            contentHash: "adv_3"
        )

        // Exact quoted phrase + exclusion
        let q1 = ParsedSearchQuery.parse("\"release notes\" -debug -app:xcode")
        XCTAssertTrue(q1.matches(todayClip, now: now))
        XCTAssertFalse(q1.matches(debugClip, now: now))

        // Excluded type
        let q2 = ParsedSearchQuery.parse("klipra -type:code")
        XCTAssertTrue(q2.matches(todayClip, now: now))
        XCTAssertFalse(q2.matches(debugClip, now: now))

        // Time windows & has:tag & is:secret
        XCTAssertTrue(ParsedSearchQuery.parse("is:today has:tag").matches(todayClip, now: now))
        XCTAssertFalse(ParsedSearchQuery.parse("is:today").matches(debugClip, now: now))
        XCTAssertTrue(ParsedSearchQuery.parse("is:yesterday").matches(debugClip, now: now))
        XCTAssertTrue(ParsedSearchQuery.parse("is:week").matches(debugClip, now: now))
        XCTAssertFalse(ParsedSearchQuery.parse("is:week").matches(oldSecretClip, now: now))
        XCTAssertTrue(ParsedSearchQuery.parse("is:secret").matches(oldSecretClip, now: now))
        XCTAssertFalse(ParsedSearchQuery.parse("is:secret").matches(todayClip, now: now))
    }

    func testSafeMathEvaluatorAndCurlParser() throws {
        // Safe arithmetic parser
        XCTAssertEqual(SmartDataDetector.evaluateSimpleMath("(1920 - 240) / 2")?.formatted, "840")
        XCTAssertEqual(SmartDataDetector.evaluateSimpleMath("2^10")?.formatted, "1024")
        XCTAssertEqual(SmartDataDetector.evaluateSimpleMath("12.5 × 4")?.formatted, "50")
        XCTAssertEqual(SmartDataDetector.evaluateSimpleMath("10 / 4")?.formatted, "2.5")
        XCTAssertNil(SmartDataDetector.evaluateSimpleMath("10 / 0"))
        XCTAssertNil(SmartDataDetector.evaluateSimpleMath("2026-12-09"))
        XCTAssertNil(SmartDataDetector.evaluateSimpleMath("42"))
        XCTAssertNil(SmartDataDetector.evaluateSimpleMath("-123"))

        // cURL parser
        let curlCmd = """
        curl -X POST 'https://api.klipra.app/v1/clips' \\
          -H 'Authorization: Bearer token' \\
          -H 'Content-Type: application/json' \\
          -d '{"ok":true}'
        """
        let parsed = try XCTUnwrap(SmartDataDetector.parseCurlCommand(curlCmd))
        XCTAssertEqual(parsed.method, "POST")
        XCTAssertEqual(parsed.url, "https://api.klipra.app/v1/clips")
        XCTAssertEqual(parsed.headerCount, 2)
        XCTAssertTrue(parsed.hasBody)

        let implicitPost = try XCTUnwrap(SmartDataDetector.parseCurlCommand("curl https://example.com/hook --json '{\"a\":1}'"))
        XCTAssertEqual(implicitPost.method, "POST")
        XCTAssertNil(SmartDataDetector.parseCurlCommand("echo hello"))
    }

    func testPhase4TextTransformsReverseNumberStripEmptySHA256() {
        XCTAssertEqual(TextTransformKind.allCases.count, 24)

        XCTAssertEqual(
            TextTransformer.transform("alpha\nbeta\ngamma", kind: .reverseLines),
            "gamma\nbeta\nalpha"
        )
        XCTAssertEqual(
            TextTransformer.transform("one\ntwo", kind: .numberLines),
            "1. one\n2. two"
        )
        XCTAssertEqual(
            TextTransformer.transform("a\n\n   \nb\n", kind: .removeEmptyLines),
            "a\nb"
        )
        let digest = TextTransformer.transform("klipra", kind: .sha256Hash)
        XCTAssertEqual(digest?.count, 64)
        XCTAssertEqual(digest, ContentClassifier.sha256Hex("klipra"))
    }

    func testImageFlipHorizontalVerticalAndSVGDimensions() throws {
        let img = NSImage(size: NSSize(width: 60, height: 30))
        img.lockFocus()
        NSColor.systemBlue.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 30, height: 30)).fill()
        NSColor.systemYellow.setFill()
        NSBezierPath(rect: NSRect(x: 30, y: 0, width: 30, height: 30)).fill()
        img.unlockFocus()

        let srcBitmap = try XCTUnwrap(img.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) })
        let hFlip = try XCTUnwrap(MediaUtilities.flippedImage(img, horizontal: true))
        XCTAssertEqual(Int(hFlip.size.width), srcBitmap.pixelsWide)
        XCTAssertEqual(Int(hFlip.size.height), srcBitmap.pixelsHigh)

        let vFlip = try XCTUnwrap(MediaUtilities.flippedImage(img, horizontal: false))
        XCTAssertEqual(Int(vFlip.size.width), srcBitmap.pixelsWide)
        XCTAssertEqual(Int(vFlip.size.height), srcBitmap.pixelsHigh)

        // SVG dimension extraction
        let svgViewBox = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 512"><rect/></svg>"#
        XCTAssertEqual(MediaUtilities.extractSVGDimensions(from: svgViewBox), "1024 × 512")

        let svgWH = #"<svg width="48px" height="24px"><circle/></svg>"#
        XCTAssertEqual(MediaUtilities.extractSVGDimensions(from: svgWH), "48 × 24")
        XCTAssertNil(MediaUtilities.extractSVGDimensions(from: "<svg></svg>"))
    }

    func testColorOKLCHConversionAccuracy() throws {
        let black = try XCTUnwrap(ParsedColor.parse("#000000"))
        XCTAssertEqual(black.oklchString, "oklch(0.0% 0 0)")

        let white = try XCTUnwrap(ParsedColor.parse("#FFFFFF"))
        XCTAssertEqual(white.oklchString, "oklch(100.0% 0 0)")

        let indigo = try XCTUnwrap(ParsedColor.parse("#6366F1"))
        XCTAssertTrue(indigo.oklchString.hasPrefix("oklch("))
        XCTAssertTrue(indigo.oklchString.hasSuffix(")"))
        XCTAssertFalse(indigo.oklchString.contains(" 0 0)"))
    }

    @MainActor
    func testRemoveDuplicateClipsPreservesPinsTagsAndCounts() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPhase4Dedup_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let colID = UUID()
        let first = ClipItem(
            type: .text,
            textContent: "Shared snippet body",
            copyCount: 2,
            isPinned: false,
            collectionIDs: [],
            tags: ["alpha"],
            contentHash: "dup_a"
        )
        let second = ClipItem(
            type: .text,
            textContent: "  Shared snippet body  ",
            copyCount: 3,
            isPinned: true,
            collectionIDs: [colID],
            tags: ["beta"],
            contentHash: "dup_b"
        )
        let distinct = ClipItem(
            type: .text,
            textContent: "Unique entry",
            contentHash: "unique_c"
        )
        store.clips = [first, second, distinct]

        let removed = store.removeDuplicateClips()
        XCTAssertEqual(removed, 1)
        XCTAssertEqual(store.clips.count, 2)

        let merged = store.clips.first { $0.id == first.id }
        XCTAssertEqual(merged?.isPinned, true)
        XCTAssertEqual(merged?.copyCount, 5)
        XCTAssertEqual(Set(merged?.tags ?? []), Set(["alpha", "beta"]))
        XCTAssertEqual(merged?.collectionIDs, [colID])

        // Second pass finds 0 duplicates
        XCTAssertEqual(store.removeDuplicateClips(), 0)
    }

    // MARK: - Phase 5 Tests: .bak Recovery, Secret Categories, 0x/OKLCH, 15 Templates, Smart Highlight & Metrics

    func testStorageAutoRecoveryFromBackupSnapshot() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPhase5Bak_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = StorageManager(baseDirectory: tempDir)
        let first = ClipItem(type: .text, textContent: "Snapshot v1", contentHash: "bak_1")
        let second = ClipItem(type: .text, textContent: "Snapshot v2", contentHash: "bak_2")

        // First save creates clips.json; second save rotates v1 into clips.json.bak
        storage.saveClips([first])
        storage.saveClips([first, second])

        // Simulate external corruption of primary clips.json
        let primaryURL = tempDir.appendingPathComponent("clips.json")
        try Data("{corrupted json".utf8).write(to: primaryURL)

        let recovered = storage.loadClips()
        XCTAssertEqual(recovered.count, 1)
        XCTAssertEqual(recovered.first?.textContent, "Snapshot v1")
    }

    func testExpandedSensitiveContentCategoriesAndConnectionURIs() {
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("sk-ant-api03-1234567890abcdefghij"),
            "API Key"
        )
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("postgres://admin:supersecret@db.internal:5432/prod"),
            "Connection URI"
        )
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("Basic dXNlcjpzdXBlcnNlY3JldHBhc3N3b3Jk"),
            "Basic Auth"
        )
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("-----BEGIN RSA PRIVATE KEY-----\nabc\n-----END RSA PRIVATE KEY-----"),
            "Private Key"
        )
        XCTAssertNil(SensitiveContentDetector.secretCategory("https://klipra.app/docs"))
    }

    func testColorParser0xHexAndOKLCHRoundTrip() throws {
        let hex0x = try XCTUnwrap(ParsedColor.parse("0x6366F1"))
        XCTAssertEqual(hex0x.hexString, "#6366F1")

        let argb0x = try XCTUnwrap(ParsedColor.parse("0x80FF0000"))
        XCTAssertEqual(argb0x.red, 1.0, accuracy: 0.01)
        XCTAssertEqual(argb0x.alpha, 128.0 / 255.0, accuracy: 0.01)

        // OKLCH round-trip fidelity
        let original = try XCTUnwrap(ParsedColor.parse("#6366F1"))
        let parsedBack = try XCTUnwrap(ParsedColor.parse(original.oklchString))
        XCTAssertEqual(parsedBack.red, original.red, accuracy: 0.02)
        XCTAssertEqual(parsedBack.green, original.green, accuracy: 0.02)
        XCTAssertEqual(parsedBack.blue, original.blue, accuracy: 0.02)
    }

    func testExpandedSnippetTemplates15Tokens() {
        XCTAssertEqual(SnippetTemplateEngine.supportedTokens.count, 15)
        let fixed = Date(timeIntervalSince1970: 1_735_689_600) // 2025-01-01 00:00:00 UTC
        let out = SnippetTemplateEngine.expand(
            "D={{date_compact}} UL={{uuid_lower}} S={{short_uuid}} T={{tomorrow}} Y={{yesterday}}",
            now: fixed,
            uuidProvider: { "550E8400-E29B-41D4-A716-446655440000" }
        )
        XCTAssertTrue(out.contains("UL=550e8400-e29b-41d4-a716-446655440000"))
        XCTAssertTrue(out.contains("S=550e8400"))
        XCTAssertFalse(out.contains("{{date_compact}}"))
        XCTAssertFalse(out.contains("{{tomorrow}}"))
        XCTAssertFalse(out.contains("{{yesterday}}"))
    }

    func testSmartSearchHighlightingAndNewCodeLanguages() {
        // New language detection
        XCTAssertEqual(
            SyntaxHighlighter.detectLanguage("FROM swift:6.0\nWORKDIR /app\nRUN swift build"),
            "Dockerfile"
        )
        XCTAssertEqual(
            SyntaxHighlighter.detectLanguage("query GetClips { clips { id title } }"),
            "GraphQL"
        )
        XCTAssertEqual(
            SyntaxHighlighter.detectLanguage("[package]\nname = \"klipra\"\nversion = \"1.0.0\""),
            "TOML"
        )
        XCTAssertEqual(
            SyntaxHighlighter.detectLanguage("kubectl get pods -n production"),
            "Shell"
        )
        XCTAssertEqual(ContentClassifier.classifyText("kubectl get pods").type, .code)
        XCTAssertEqual(ContentClassifier.classifyText("http://[::1]:3000/api").type, .link)

        // Smart search highlighting ignores operators (-debug, type:code) and highlights positive tokens only
        let highlighted = SyntaxHighlighter.highlightSearchMatches(
            in: "Klipra release notes without debug noise",
            query: "type:text \"release notes\" -debug"
        )
        let highlightedRuns = highlighted.runs.filter { $0.backgroundColor != nil }
        XCTAssertEqual(highlightedRuns.count, 1)
        let matchedSubstring = String(highlighted[highlightedRuns[0].range].characters)
        XCTAssertEqual(matchedSubstring, "release notes")
    }

    @MainActor
    func testTextMetricsReadingTimeAndQueueStalePruning() {
        let longCJK = String(repeating: "剪贴板效率工具", count: 40) // 280 CJK chars -> >= 1 min read
        let cjkMetrics = TextMetrics.analyze(longCJK)
        XCTAssertEqual(cjkMetrics.cjkCharacterCount, 280)
        XCTAssertGreaterThanOrEqual(cjkMetrics.estimatedReadingMinutes, 1)

        let shortMetrics = TextMetrics.analyze("Hello Klipra")
        XCTAssertEqual(shortMetrics.estimatedReadingMinutes, 0)

        // Queue stale ID pruning
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraPhase5Queue_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let clip = store.addTextClip("Valid queued clip")
        let ghostID = UUID()
        store.pasteQueueIDs = [ghostID, clip.id, clip.id]

        let pruned = store.pruneStaleQueueIDs()
        XCTAssertEqual(pruned, 2, "Must remove both the ghost ID and duplicate ID")
        XCTAssertEqual(store.pasteQueueIDs, [clip.id])
    }

    func testNotchVisualStylesExternalDisplayAndTriggerSettingsBackwardsCompat() throws {
        // Legacy settings JSON missing Notch style, external display mode, trigger mode, size & delay
        let legacyJSON = #"{"notchShelfEnabled":true,"notchHoverToOpen":false}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.notchVisualStyle, .obsidian)
        XCTAssertEqual(decoded.notchExternalDisplayMode, .autoHideEdge)
        XCTAssertEqual(decoded.notchTriggerMode, .clickOnly)
        XCTAssertEqual(decoded.notchShelfSize, .standard)
        XCTAssertEqual(decoded.notchCollapseDelay, .balanced)
        XCTAssertTrue(decoded.notchDoubleClickPastesLatest)
        XCTAssertTrue(decoded.notchShowCapturePulse)
        XCTAssertTrue(decoded.notchHideInFullScreen)

        // Round-trip all new Notch customization fields
        var custom = AppSettings()
        custom.notchVisualStyle = .cyberNeon
        custom.notchExternalDisplayMode = .belowMenuBar
        custom.notchTriggerMode = .hoverInstant
        custom.notchShelfSize = .spacious
        custom.notchCollapseDelay = .relaxed
        custom.notchDoubleClickPastesLatest = false
        custom.notchShowCapturePulse = false
        custom.notchHideInFullScreen = false
        let encoded = try JSONEncoder().encode(custom)
        let roundTrip = try JSONDecoder().decode(AppSettings.self, from: encoded)
        XCTAssertEqual(roundTrip.notchVisualStyle, .cyberNeon)
        XCTAssertEqual(roundTrip.notchExternalDisplayMode, .belowMenuBar)
        XCTAssertEqual(roundTrip.notchTriggerMode, .hoverInstant)
        XCTAssertEqual(roundTrip.notchShelfSize, .spacious)
        XCTAssertEqual(roundTrip.notchCollapseDelay, .relaxed)
        XCTAssertEqual(roundTrip.notchDoubleClickPastesLatest, false)
        XCTAssertEqual(roundTrip.notchShowCapturePulse, false)
        XCTAssertEqual(roundTrip.notchHideInFullScreen, false)
        XCTAssertEqual(NotchVisualStyle.allCases.count, 8)
        XCTAssertEqual(NotchAccentTint.allCases.count, 7)
        XCTAssertEqual(NotchCardStyle.allCases.count, 3)
        XCTAssertEqual(NotchAnimationStyle.allCases.count, 4)
        XCTAssertEqual(NotchWhisperStyle.allCases.count, 3)
        XCTAssertEqual(NotchExternalDisplayMode.allCases.count, 4)
        XCTAssertEqual(NotchTriggerMode.allCases.count, 3)
        XCTAssertEqual(NotchShelfSize.allCases.count, 3)
        XCTAssertEqual(NotchCollapseDelay.allCases.count, 3)
    }

    func testNotchGeometryEngineExternalDisplayNeverBlocksMenuBar() {
        let external4K = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1415), // 25pt macOS menu bar
            safeAreaTop: 0,
            hardwareNotchWidth: 0
        )

        // 1. Default autoHideEdge collapsed -> ultra-slim 9pt interactive whisper bar
        let whisperSolution = NotchGeometryEngine.solve(
            screen: external4K,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(whisperSolution.isWhisperEdgeMode)
        XCTAssertLessThanOrEqual(whisperSolution.interactiveTopHeight, 10)
        XCTAssertLessThanOrEqual(whisperSolution.hotZoneRect.height, 16)
        XCTAssertFalse(whisperSolution.isSuppressedForFullScreen)

        // 2. autoHideEdge during capture pulse -> floats BELOW menu bar so icons stay untouched!
        let pulseSolution = NotchGeometryEngine.solve(
            screen: external4K,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: true,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(pulseSolution.isFloatingBelowMenuBar)
        XCTAssertTrue(pulseSolution.usesFloatingLevel)
        XCTAssertLessThan(pulseSolution.panelFrame.maxY, external4K.visibleFrame.maxY)

        // 3. belowMenuBar expanded -> sits cleanly underneath visibleFrame.maxY
        let belowSolution = NotchGeometryEngine.solve(
            screen: external4K,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: true,
                hasInlineQueueBar: true,
                isHoveringPill: false,
                externalDisplayMode: .belowMenuBar,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(belowSolution.isFloatingBelowMenuBar)
        XCTAssertLessThan(belowSolution.panelFrame.maxY, external4K.visibleFrame.maxY)
        XCTAssertGreaterThan(belowSolution.shellHeight, NotchShelfSize.standard.expandedBaseHeight + 50)
    }

    func testNotchGeometryEnginePortraitClampHardwareNotchAndFullScreenSuppression() {
        // Portrait 720px narrow external screen with spacious shelf -> clamps safely within screen bounds
        let portrait = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 720, height: 1280),
            visibleFrame: NSRect(x: 0, y: 0, width: 720, height: 1255),
            safeAreaTop: 0,
            hardwareNotchWidth: 0
        )
        let clamped = NotchGeometryEngine.solve(
            screen: portrait,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .spacious,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertLessThanOrEqual(clamped.shellWidth, portrait.frame.width - 36)
        XCTAssertGreaterThanOrEqual(clamped.panelFrame.minX, portrait.frame.minX)
        XCTAssertLessThanOrEqual(clamped.panelFrame.maxX, portrait.frame.maxX)

        // MacBook Pro hardware notch screen uses measured physical camera notch width
        let mbpNotch = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 204
        )
        let mbpCollapsed = NotchGeometryEngine.solve(
            screen: mbpNotch,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(mbpCollapsed.hasHardwareNotch)
        XCTAssertFalse(mbpCollapsed.isWhisperEdgeMode)
        XCTAssertEqual(mbpCollapsed.hardwareNotchWidth, 204)
        XCTAssertGreaterThanOrEqual(mbpCollapsed.shellWidth, 204 + 136)

        // Full-screen video/app screen (visibleFrame == frame, no notch) -> auto-suppressed when collapsed
        let fullScreen = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            safeAreaTop: 0,
            hardwareNotchWidth: 0
        )
        let suppressed = NotchGeometryEngine.solve(
            screen: fullScreen,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(suppressed.isSuppressedForFullScreen)

        // Explicitly triggered via hotkey overrides full-screen suppression
        let forced = NotchGeometryEngine.solve(
            screen: fullScreen,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: true
            )
        )
        XCTAssertFalse(forced.isSuppressedForFullScreen)
    }

    func testNotchVisualStyleCyclingTabNavigationAndPaletteTokens() {
        // Verify full cycle across all 6 visual styles returns to start
        var cursor = NotchVisualStyle.obsidian
        var visited: [NotchVisualStyle] = [cursor]
        for _ in 0..<(NotchVisualStyle.allCases.count - 1) {
            cursor = cursor.next
            visited.append(cursor)
        }
        XCTAssertEqual(Set(visited), Set(NotchVisualStyle.allCases))
        XCTAssertEqual(cursor.next, .obsidian)

        // Verify NotchTab forward & backward cycling
        XCTAssertEqual(NotchTab.recent.next, .visuals)
        XCTAssertEqual(NotchTab.visuals.next, .pinned)
        XCTAssertEqual(NotchTab.pinned.next, .recent)
        XCTAssertEqual(NotchTab.recent.previous, .pinned)
        XCTAssertEqual(NotchTab.pinned.previous, .visuals)

        // Verify every style constructs a valid surface palette with positive rim line width
        for style in NotchVisualStyle.allCases {
            let palette = NotchStylePalette(style: style)
            XCTAssertGreaterThan(palette.rimLineWidth, 0.9)
            XCTAssertGreaterThan(palette.specularTopOpacity, 0.0)
        }
        XCTAssertTrue(NotchStylePalette(style: .sunsetGlow).supportsAnimatedRim)
        XCTAssertTrue(NotchStylePalette(style: .emeraldGlass).supportsAnimatedRim)
        XCTAssertFalse(NotchStylePalette(style: .minimal).supportsAnimatedRim)
    }

    func testNotchPhase2SettingsGeometryDrawersAndMotionPresets() throws {
        // Backwards compatibility when decoding v1.2 JSON missing v1.3 fields
        let v12JSON = #"{"notchVisualStyle":"titanium","notchShelfSize":"spacious"}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(v12JSON.utf8))
        XCTAssertEqual(decoded.notchVisualStyle, .titanium)
        XCTAssertEqual(decoded.notchShelfSize, .spacious)
        XCTAssertEqual(decoded.notchAccentTint, .dynamic)
        XCTAssertEqual(decoded.notchCardStyle, .richVisual)
        XCTAssertEqual(decoded.notchAnimationStyle, .silky)
        XCTAssertEqual(decoded.notchWhisperStyle, .subtleGlow)

        // Round-trip all v1.3 visual/interaction/motion fields
        var v13 = AppSettings()
        v13.notchVisualStyle = .emeraldGlass
        v13.notchAccentTint = .cyan
        v13.notchCardStyle = .compactList
        v13.notchAnimationStyle = .bouncy
        v13.notchWhisperStyle = .pillDot
        let roundTrip = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(v13))
        XCTAssertEqual(roundTrip.notchVisualStyle, .emeraldGlass)
        XCTAssertEqual(roundTrip.notchAccentTint, .cyan)
        XCTAssertEqual(roundTrip.notchCardStyle, .compactList)
        XCTAssertEqual(roundTrip.notchAnimationStyle, .bouncy)
        XCTAssertEqual(roundTrip.notchWhisperStyle, .pillDot)

        // Geometry engine height accounting for Style Ribbon (+42) and Inline Quick Inspector (+124)
        let screen = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 196
        )
        let baseExpanded = NotchGeometryEngine.solve(
            screen: screen,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: false,
                showStyleDrawer: false,
                showInlineInspector: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                shelfMode: .carousel,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        let withDrawers = NotchGeometryEngine.solve(
            screen: screen,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: true,
                showStyleDrawer: true,
                showInlineInspector: true,
                hasInlineQueueBar: true,
                isHoveringPill: false,
                shelfMode: .carousel,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertEqual(withDrawers.shellHeight - baseExpanded.shellHeight, 38 + 42 + 124 + 32, accuracy: 0.5)
        XCTAssertGreaterThan(withDrawers.hotZoneRect.height, withDrawers.shellHeight)

        // Verify accent tint swatch & card width multiplier invariants
        XCTAssertNil(NotchAccentTint.dynamic.fixedColor)
        XCTAssertNotNil(NotchAccentTint.rose.fixedColor)
        XCTAssertLessThan(NotchCardStyle.compactList.widthMultiplier, NotchCardStyle.richVisual.widthMultiplier)
        XCTAssertEqual(NotchTab.recent.orderIndex, 0)
        XCTAssertEqual(NotchTab.visuals.orderIndex, 1)
        XCTAssertEqual(NotchTab.pinned.orderIndex, 2)
    }

    func testNotchFourDifferentiatedFormModesGeometryAndBackwardsCompat() throws {
        // Legacy JSON without notchShelfMode defaults cleanly to .commandList (Split Inspector)
        let legacyJSON = #"{"notchShelfEnabled":true,"notchVisualStyle":"obsidian"}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.notchShelfMode, .commandList)

        // Round-trip every NotchShelfMode & verify full cycling
        var modeCursor = NotchShelfMode.commandList
        var seen: [NotchShelfMode] = []
        for _ in 0..<NotchShelfMode.allCases.count {
            seen.append(modeCursor)
            var s = AppSettings()
            s.notchShelfMode = modeCursor
            let rt = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
            XCTAssertEqual(rt.notchShelfMode, modeCursor)
            modeCursor = modeCursor.next
        }
        XCTAssertEqual(Set(seen), Set(NotchShelfMode.allCases))
        // Legacy "miniStrip" & "bentoGrid" settings JSON gracefully migrate to .wingTabs without failing decode!
        for legacyRaw in ["miniStrip", "bentoGrid"] {
            let legacyModeJSON = #"{"notchShelfMode":"\#(legacyRaw)","notchShelfEnabled":true}"#
            let migrated = try JSONDecoder().decode(AppSettings.self, from: Data(legacyModeJSON.utf8))
            XCTAssertEqual(migrated.notchShelfMode, .wingTabs)
            XCTAssertTrue(migrated.notchShelfEnabled)
        }

        XCTAssertEqual(modeCursor, .commandList)
        XCTAssertEqual(NotchShelfMode.allCases.count, 3)
        XCTAssertEqual(NotchVisualStyle.curatedPrimary.count, 4)

        // Verify all 3 modes produce genuinely distinct physical silhouettes & proportions!
        let screen = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 196
        )
        func solve(_ mode: NotchShelfMode) -> NotchLayoutSolution {
            NotchGeometryEngine.solve(
                screen: screen,
                request: NotchLayoutRequest(
                    isExpanded: true,
                    isPulsing: false,
                    showSearchField: false,
                    hasInlineQueueBar: false,
                    isHoveringPill: false,
                    shelfMode: mode,
                    externalDisplayMode: .autoHideEdge,
                    shelfSize: .standard,
                    hideInFullScreen: true,
                    forceShowInFullScreen: false
                )
            )
        }

        let carousel = solve(.carousel)
        let splitInspector = solve(.commandList)
        let wingTabs = solve(.wingTabs)

        // Every mode on a notched MacBook reserves >= safeAreaTop clearance above its interactive UI
        for mode in NotchShelfMode.allCases {
            XCTAssertGreaterThanOrEqual(
                NotchGeometryEngine.expandedTopNotchClearance(
                    hasHardwareNotch: true,
                    notchBaseHeight: 37,
                    mode: mode
                ),
                37,
                "\(mode) must clear the physical camera notch on notched MacBooks"
            )
            XCTAssertEqual(
                NotchGeometryEngine.expandedTopNotchClearance(
                    hasHardwareNotch: false,
                    notchBaseHeight: 32,
                    mode: mode
                ),
                0
            )
        }

        // Split Inspector has spacious 2-column Raycast proportions (708pt wide, > 340pt tall)
        XCTAssertEqual(splitInspector.shellWidth, 708, accuracy: 1)
        XCTAssertGreaterThan(splitInspector.shellHeight, 340)
        // Wing Tabs is ultra-slim (< 105pt tall, less than half of Filmstrip Tray!)
        XCTAssertLessThanOrEqual(wingTabs.shellHeight, 105)
        XCTAssertLessThan(wingTabs.shellHeight, carousel.shellHeight * 0.5)
        // Filmstrip Tray is wide horizontal visual deck
        XCTAssertGreaterThan(carousel.shellWidth, splitInspector.shellWidth)
        // All 3 modes have distinct (width, height) silhouettes
        let silhouettes = Set([
            "\(Int(carousel.shellWidth))x\(Int(carousel.shellHeight))",
            "\(Int(splitInspector.shellWidth))x\(Int(splitInspector.shellHeight))",
            "\(Int(wingTabs.shellWidth))x\(Int(wingTabs.shellHeight))"
        ])
        XCTAssertEqual(silhouettes.count, 3)
    }

    func testScreenshotDetectionFilenamesTempPathsAndSourceKeywords() {
        // Simplified Chinese "截图", Traditional "截圖", "截屏", Japanese, English & third-party tools
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("截图 2026-12-10 14.30.01.png"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("截屏2026-12-10 14.30.01.jpg"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("CleanShot 2026-12-10 at 14.30.01.heic"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("PixPin_20261210_143001.webp"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("Snipaste_2026-12-10.png"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("屏幕快照 2026-12-10.png"))
        XCTAssertTrue(ScreenshotWatcher.isLikelyScreenshotFilename("MySnap 01.png", customPrefix: "MySnap"))
        XCTAssertFalse(ScreenshotWatcher.isLikelyScreenshotFilename(".Screenshot 2026-12-10.png"))
        XCTAssertFalse(ScreenshotWatcher.isLikelyScreenshotFilename("vacation_photo.png"))
        XCTAssertFalse(ScreenshotWatcher.isLikelyScreenshotFilename("Screenshot notes.txt"))

        // Temporary/cache screenshot file detection (including extensionless temp files)
        XCTAssertTrue(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/var/folders/ab/cd/T/shot_123")))
        XCTAssertTrue(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/tmp/wechat_cap.png")))
        XCTAssertFalse(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/Users/test/Desktop/design.png")))
        XCTAssertFalse(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/tmp/report.pdf")))

        // Third-party screenshot tool recognition
        XCTAssertTrue(ClipboardMonitor.isLikelyScreenshotSource(bundleID: "com.apple.screencaptureui", appName: nil))
        XCTAssertTrue(ClipboardMonitor.isLikelyScreenshotSource(bundleID: "com.tencent.xinWeChat", appName: "WeChat"))
        XCTAssertTrue(ClipboardMonitor.isLikelyScreenshotSource(bundleID: "com.bytedance.feishu", appName: "Feishu"))
        XCTAssertTrue(ClipboardMonitor.isLikelyScreenshotSource(bundleID: nil, appName: "PixPin"))
        XCTAssertFalse(ClipboardMonitor.isLikelyScreenshotSource(bundleID: "com.apple.Safari", appName: "Safari"))
    }

    @MainActor
    func testNotchBentoPaginationAndFullItemBrowsingUpTo36() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraBentoPages_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        for i in 1...15 {
            _ = store.addTextClip("Clip item #\(i)")
        }

        let model = NotchShelfModel()
        model.ensureValidSelection(from: store)
        XCTAssertEqual(model.items(from: store).count, 15)

        // Page 1 (items 0..5)
        let p0 = model.bentoPageInfo(in: store, pageSize: 6)
        XCTAssertEqual(p0.page, 0)
        XCTAssertEqual(p0.totalPages, 3)
        XCTAssertEqual(p0.pageItems.count, 6)

        // Jump to Page 2 (items 6..11)
        model.jumpToBentoPage(1, in: store, pageSize: 6)
        let p1 = model.bentoPageInfo(in: store, pageSize: 6)
        XCTAssertEqual(p1.page, 1)
        XCTAssertEqual(p1.pageStart, 6)
        XCTAssertEqual(p1.pageItems.count, 6)

        // Jump to Page 3 (remaining 3 items: 12..14)
        model.jumpToBentoPage(2, in: store, pageSize: 6)
        let p2 = model.bentoPageInfo(in: store, pageSize: 6)
        XCTAssertEqual(p2.page, 2)
        XCTAssertEqual(p2.pageStart, 12)
        XCTAssertEqual(p2.pageItems.count, 3)

        // Clamping past last page stays cleanly on last page
        model.jumpToBentoPage(99, in: store, pageSize: 6)
        XCTAssertEqual(model.bentoPageInfo(in: store, pageSize: 6).page, 2)
    }

    // MARK: - 20-Round Bugfix Audit Regression Tests (v1.4.4)

    @MainActor
    func testExportFilenameSanitizationAndDoubleExtensionGuard() {
        XCTAssertEqual(
            ClipboardStore.sanitizedExportFilename("a/b:c\\d\nline2", maxLength: 40),
            "a-b-c-d line2"
        )
        XCTAssertEqual(
            ClipboardStore.sanitizedExportFilename("screenshot.png", strippingExtension: "png"),
            "screenshot"
        )
        XCTAssertEqual(
            ClipboardStore.sanitizedExportFilename("...hidden", strippingExtension: nil),
            "hidden"
        )
        XCTAssertEqual(
            ClipboardStore.sanitizedExportFilename("   \n\t   "),
            "Klipra"
        )
        let longName = String(repeating: "x", count: 120)
        XCTAssertEqual(
            ClipboardStore.sanitizedExportFilename(longName, maxLength: 48).count,
            48
        )
    }

    @MainActor
    func testClearHistoryAndDeleteClipCleanUpQueueMultiSelectPreviewAndUndo() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraCleanupAudit_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let pinned = store.addTextClip("Pinned clip", isPinned: true)
        let normal1 = store.addTextClip("Normal clip 1")
        let normal2 = store.addTextClip("Normal clip 2")

        store.multiSelectedClipIDs = [pinned.id, normal1.id, normal2.id]
        store.pasteQueueIDs = [normal1.id, pinned.id, normal2.id]
        store.previewClipID = normal2.id

        // Deleting a single clip removes it from multiSelectedClipIDs & pasteQueueIDs
        store.deleteClip(normal1)
        XCTAssertFalse(store.multiSelectedClipIDs.contains(normal1.id))
        XCTAssertFalse(store.pasteQueueIDs.contains(normal1.id))
        XCTAssertTrue(store.canUndoDelete)

        // Clearing unpinned prunes unpinned from queue/multi-select and clears dangling previewClipID
        store.clearHistory(keepPinned: true)
        XCTAssertEqual(store.clips.map(\.id), [pinned.id])
        XCTAssertEqual(store.pasteQueueIDs, [pinned.id])
        XCTAssertEqual(store.multiSelectedClipIDs, [pinned.id])
        XCTAssertNil(store.previewClipID)

        // Full clear removes everything including undo buffer
        store.previewClipID = pinned.id
        store.clearHistory(keepPinned: false)
        XCTAssertTrue(store.clips.isEmpty)
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
        XCTAssertTrue(store.multiSelectedClipIDs.isEmpty)
        XCTAssertNil(store.previewClipID)
        XCTAssertFalse(store.canUndoDelete)
    }

    func testIPv6StrictValidationAndMathSmallFractionDepthGuard() {
        // Valid IPv4 & IPv6
        XCTAssertEqual(SmartDataDetector.detectIPAddress("192.168.1.42"), "192.168.1.42")
        XCTAssertEqual(SmartDataDetector.detectIPAddress("::1"), "::1")
        XCTAssertEqual(SmartDataDetector.detectIPAddress("2001:db8::1"), "2001:db8::1")
        XCTAssertEqual(SmartDataDetector.detectIPAddress("::ffff:192.0.2.128"), "::ffff:192.0.2.128")

        // Reject timestamps and malformed colons that previously passed naive IPv6 check
        XCTAssertNil(SmartDataDetector.detectIPAddress("12:34:56"))
        XCTAssertNil(SmartDataDetector.detectIPAddress("09:30:00"))
        XCTAssertNil(SmartDataDetector.detectIPAddress(":::"))
        XCTAssertNil(SmartDataDetector.detectIPAddress("dead::beef::1"))

        // Small non-zero fraction must not round down to "0"
        let tiny = SmartDataDetector.evaluateSimpleMath("1 / 10000000")
        XCTAssertNotNil(tiny)
        XCTAssertNotEqual(tiny?.formatted, "0")

        // Pathological deeply-nested parentheses rejected cleanly by depth guard
        let deepParens = String(repeating: "(", count: 40) + "1+1" + String(repeating: ")", count: 40)
        XCTAssertNil(SmartDataDetector.evaluateSimpleMath(deepParens))
    }

    func testDataURIO1CharacterCountFastSnippetAndQRCorrectionLevels() {
        let base64 = String(repeating: "ABCD1234", count: 50)
        let payload = DataURIPayload(mimeType: "image/png", rawBase64: base64, originalByteCount: 300)
        let title = "Hero \"Banner\"\nV2"

        for format in DataURIFormat.allCases {
            let full = payload.formatted(as: format, title: title)
            XCTAssertEqual(
                payload.formattedCharacterCount(for: format, title: title),
                full.count,
                "O(1) formattedCharacterCount must match exact string length for \(format)"
            )
            let snippet = payload.previewSnippet(for: format, title: title, maxLength: 120)
            XCTAssertTrue(snippet.contains(" ... "))
            XCTAssertLessThanOrEqual(snippet.count, 130)
        }

        // QR export succeeds across M / Q / H correction levels
        for level in ["M", "Q", "H"] {
            let png = MediaUtilities.generateExportableQRCodePNG(
                from: "https://github.com/sayhia/klipra",
                pixelSize: 256,
                correctionLevel: level
            )
            XCTAssertNotNil(png, "QR PNG generation must succeed for correction level \(level)")
        }
    }

    // MARK: - Notch Shelf 50-Round Polish Regression Tests (Rounds 101-150 / v1.5.0)

    func testNotchSplitWingNotchHeightDeltasAndMacBookAirProProportions() {
        let mbAir = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1470, height: 956),
            visibleFrame: NSRect(x: 0, y: 0, width: 1470, height: 924),
            safeAreaTop: 32,
            hardwareNotchWidth: 186
        )
        let mbPro = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 204
        )

        for screen in [mbAir, mbPro] {
            for mode in NotchShelfMode.allCases {
                let sol = NotchGeometryEngine.solve(
                    screen: screen,
                    request: NotchLayoutRequest(
                        isExpanded: true,
                        isPulsing: false,
                        showSearchField: false,
                        hasInlineQueueBar: false,
                        isHoveringPill: false,
                        shelfMode: mode,
                        externalDisplayMode: .autoHideEdge,
                        shelfSize: .standard,
                        hideInFullScreen: true,
                        forceShowInFullScreen: false
                    )
                )
                XCTAssertTrue(sol.hasHardwareNotch)
                XCTAssertGreaterThanOrEqual(sol.notchBaseHeight, screen.safeAreaTop)
                XCTAssertLessThanOrEqual(sol.panelFrame.width, screen.frame.width)
                // Split-wing Split Inspector & Wing Tabs must stay sleek without bloated blank top foreheads
                if mode == .commandList || mode == .wingTabs {
                    let delta = sol.shellHeight - mode.baseExpandedHeight
                    XCTAssertLessThanOrEqual(delta, 20, "\(mode) split-wing header should add compact delta only")
                }
            }
        }
    }

    @MainActor
    func testNotchShelfModelQuickFilterSearchAndBoundaryClamping() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraNotchModelPolish_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let link = store.addTextClip("https://github.com/sayhia/klipra")
        let code = store.addTextClip("func greet() { print(\"hello\") }")
        let color = store.addTextClip("#6366F1", isPinned: true)

        let model = NotchShelfModel()
        model.ensureValidSelection(from: store)
        XCTAssertEqual(model.items(from: store).count, 3)

        // Filter by pinned tab
        model.activeTab = .pinned
        XCTAssertEqual(model.items(from: store).map(\.id), [color.id])

        // Filter by quickTypeFilter = .code on recent tab
        model.activeTab = .recent
        model.quickTypeFilter = .code
        XCTAssertEqual(model.items(from: store).map(\.id), [code.id])

        // Structured search query narrows cleanly
        model.quickTypeFilter = nil
        model.searchQuery = "github"
        XCTAssertEqual(model.items(from: store).map(\.id), [link.id])

        // Boundary clamping never crashes when moving past ends
        model.searchQuery = ""
        model.ensureValidSelection(from: store)
        model.moveSelection(by: -99, in: store)
        XCTAssertEqual(model.selectedItemID, model.items(from: store).first?.id)
        model.moveSelection(by: 99, in: store)
        XCTAssertEqual(model.selectedItemID, model.items(from: store).last?.id)
    }

    // MARK: - Auto-Update & About Tab Tests (v1.6.0)

    func testUpdateServiceSemanticVersionComparisonAssetSelectionAndSettingsCompat() throws {
        // Semantic version comparisons (with/without leading 'v' and multi-digit minor versions)
        XCTAssertTrue(UpdateService.isVersion("v1.6.0", newerThan: "1.5.2"))
        XCTAssertTrue(UpdateService.isVersion("1.10.0", newerThan: "1.9.9"))
        XCTAssertTrue(UpdateService.isVersion("2.0", newerThan: "1.9.9"))
        XCTAssertFalse(UpdateService.isVersion("v1.5.2", newerThan: "1.5.2"))
        XCTAssertFalse(UpdateService.isVersion("1.4.9", newerThan: "1.5.2"))
        XCTAssertEqual(UpdateService.normalizeVersion("v1.6.0-beta.1"), "1.6.0")

        // Per-architecture ZIP asset matching
        let assets = [
            GitHubReleaseAsset(name: "Klipra-1.6.0-macOS-arm64.dmg", browserDownloadURL: "https://example.com/arm64.dmg", size: 100),
            GitHubReleaseAsset(name: "Klipra-1.6.0-macOS-arm64.zip", browserDownloadURL: "https://example.com/arm64.zip", size: 100),
            GitHubReleaseAsset(name: "Klipra-1.6.0-macOS-x86_64.zip", browserDownloadURL: "https://example.com/x86_64.zip", size: 100),
            GitHubReleaseAsset(name: "klipra.rb", browserDownloadURL: "https://example.com/klipra.rb", size: 10)
        ]
        XCTAssertEqual(
            UpdateService.selectMatchingAsset(from: assets, preferArm64: true)?.name,
            "Klipra-1.6.0-macOS-arm64.zip"
        )
        XCTAssertEqual(
            UpdateService.selectMatchingAsset(from: assets, preferArm64: false)?.name,
            "Klipra-1.6.0-macOS-x86_64.zip"
        )

        // Universal ZIP fallback when arch-specific zip is absent
        let universalOnly = [
            GitHubReleaseAsset(name: "Klipra-1.6.0-macOS-universal.zip", browserDownloadURL: "https://example.com/univ.zip", size: 200)
        ]
        XCTAssertEqual(
            UpdateService.selectMatchingAsset(from: universalOnly, preferArm64: true)?.name,
            "Klipra-1.6.0-macOS-universal.zip"
        )

        // Legacy settings JSON without autoCheckUpdates defaults cleanly to true
        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data(#"{}"#.utf8))
        XCTAssertTrue(legacy.autoCheckUpdates)
    }

    // MARK: - Holistic Polish Regression Tests (v1.7.0)

    func testUpdateStatusAvailabilityHelpersAndEquatableSemantics() throws {
        let release = UpdateReleaseInfo(
            version: "1.7.0",
            tagName: "v1.7.0",
            title: "Klipra v1.7.0",
            releaseNotes: "Holistic polish across timeline, preview, menu bar & HUD.",
            htmlURL: try XCTUnwrap(URL(string: "https://github.com/sayhia/klipra/releases/tag/v1.7.0")),
            downloadURL: try XCTUnwrap(URL(string: "https://github.com/sayhia/klipra/releases/download/v1.7.0/Klipra-1.7.0-macOS-arm64.zip")),
            assetSizeBytes: 4_200_000,
            publishedDate: Date()
        )

        let idle = UpdateStatus.idle
        let checking = UpdateStatus.checking
        let upToDate = UpdateStatus.upToDate(checkedAt: Date())
        let available = UpdateStatus.available(release)
        let downloading = UpdateStatus.downloading(progress: 0.45, release: release)
        let installing = UpdateStatus.installing(release)
        let failed = UpdateStatus.failed("Network timeout")

        XCTAssertFalse(idle.hasUpdateAvailable)
        XCTAssertNil(idle.availableRelease)
        XCTAssertFalse(checking.hasUpdateAvailable)
        XCTAssertFalse(upToDate.hasUpdateAvailable)
        XCTAssertTrue(available.hasUpdateAvailable)
        XCTAssertEqual(available.availableRelease, release)
        XCTAssertTrue(downloading.hasUpdateAvailable)
        XCTAssertEqual(downloading.availableRelease, release)
        XCTAssertTrue(installing.hasUpdateAvailable)
        XCTAssertEqual(installing.availableRelease, release)
        XCTAssertFalse(failed.hasUpdateAvailable)
        XCTAssertNil(failed.availableRelease)
    }

    func testSmartDataDetectorIPv4UUIDAndEntityExtractionParity() {
        XCTAssertEqual(SmartDataDetector.detectIPAddress("192.168.1.42"), "192.168.1.42")
        XCTAssertNil(SmartDataDetector.detectIPAddress("999.168.1.42"))
        XCTAssertEqual(
            SmartDataDetector.detectUUID("550e8400-e29b-41d4-a716-446655440000"),
            "550e8400-e29b-41d4-a716-446655440000"
        )
        XCTAssertNil(SmartDataDetector.detectUUID("not-a-uuid"))

        let prose = "Reach out to design@klipra.app or visit https://klipra.app with accent #6366F1."
        XCTAssertEqual(SmartDataDetector.extractEmails(from: prose), ["design@klipra.app"])
        XCTAssertEqual(SmartDataDetector.extractURLs(from: prose), ["https://klipra.app"])
        XCTAssertEqual(SmartDataDetector.extractHexColors(from: prose), ["#6366F1"])
    }

    func testColorOKLCHAndClipCardFormattingConsistency() throws {
        let emerald = try XCTUnwrap(ParsedColor.parse("#10B981"))
        XCTAssertEqual(emerald.hexString, "#10B981")
        XCTAssertTrue(emerald.oklchString.hasPrefix("oklch("))
        XCTAssertTrue(emerald.hslString.hasPrefix("hsl("))
        XCTAssertTrue(emerald.rgbString.hasPrefix("rgb("))
        XCTAssertEqual(emerald.shadePalette.count, 5)
        XCTAssertGreaterThanOrEqual(emerald.harmonyPalette.count, 3)

        // Ensure 3 curated notch modes only (legacy miniStrip & bentoGrid migrate cleanly to .wingTabs)
        XCTAssertEqual(NotchShelfMode.allCases, [.commandList, .carousel, .wingTabs])
        let legacySettings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"notchShelfMode":"miniStrip"}"#.utf8))
        XCTAssertEqual(legacySettings.notchShelfMode, .wingTabs)
    }

    // MARK: - Holistic Polish Phase 2 Regression Tests (v1.8.0)

    func testSVGDimensionsExtractionAcrossViewBoxAndExplicitAttributes() {
        let explicitSVG = #"<svg width="128" height="64" xmlns="http://www.w3.org/2000/svg"></svg>"#
        XCTAssertEqual(MediaUtilities.extractSVGDimensions(from: explicitSVG), "128 × 64")

        let viewBoxSVG = #"<svg viewBox="0 0 240 120"><rect width="240" height="120"/></svg>"#
        XCTAssertEqual(MediaUtilities.extractSVGDimensions(from: viewBoxSVG), "240 × 120")

        XCTAssertNil(MediaUtilities.extractSVGDimensions(from: "not an svg"))
    }

    func testCardDensityDimensionsMonotonicAndSettingsDeepLinkNotification() {
        XCTAssertLessThan(CardDensity.compact.cardWidth, CardDensity.comfortable.cardWidth)
        XCTAssertLessThan(CardDensity.comfortable.cardWidth, CardDensity.spacious.cardWidth)
        XCTAssertLessThan(CardDensity.compact.cardHeight, CardDensity.comfortable.cardHeight)
        XCTAssertLessThan(CardDensity.comfortable.cardHeight, CardDensity.spacious.cardHeight)
        XCTAssertEqual(AppCoordinator.selectSettingsSectionNotification.rawValue, "klipra.selectSettingsSection")
    }

    @MainActor
    func testTimelineFilterCyclingEdgeJumpsAndResetAllFilters() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraV180Timeline_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let a = store.addTextClip("Alpha note", sourceAppName: "Notes")
        let b = store.addTextClip("https://klipra.app", sourceAppName: "Safari")
        let c = store.addTextClip("#6366F1", sourceAppName: "Figma", isPinned: true)

        store.ensureValidSelection()
        store.jumpToEdge(first: true)
        XCTAssertEqual(store.selectedClipID, store.filteredClips.first?.id)
        store.jumpToEdge(first: false)
        XCTAssertEqual(store.selectedClipID, store.filteredClips.last?.id)

        // Cycle filters forward & backward
        XCTAssertEqual(store.activeFilter, .all)
        store.cycleFilter(forward: true)
        XCTAssertNotEqual(store.activeFilter, .all)
        store.cycleFilter(forward: false)
        XCTAssertEqual(store.activeFilter, .all)

        // Apply compound filters then reset cleanly
        store.searchQuery = "Figma"
        store.selectedSourceApp = "Figma"
        store.activeFilter = .pinned
        store.resetAllFilters()
        XCTAssertEqual(store.searchQuery, "")
        XCTAssertNil(store.selectedSourceApp)
        XCTAssertEqual(store.activeFilter, .all)
        XCTAssertEqual(Set(store.filteredClips.map(\.id)), Set([a.id, b.id, c.id]))
    }

    // MARK: - Native macOS Aesthetic & Holistic Polish Tests (v2.0.0)

    func testDefaultCollectionsAndClipTypeMetadataAcrossAllLanguages() {
        XCTAssertEqual(ClipCollection.defaults.count, 3)
        for col in ClipCollection.defaults {
            XCTAssertFalse(col.name.isEmpty)
            XCTAssertFalse(col.icon.isEmpty)
            XCTAssertNotNil(ParsedColor.parse(col.accentHex), "Collection \(col.name) must have valid hex \(col.accentHex)")
        }

        for type in ClipType.allCases {
            XCTAssertFalse(type.systemImage.isEmpty)
            for lang in AppLanguage.allCases {
                XCTAssertFalse(type.localizedName(in: lang).isEmpty)
            }
        }
    }

    func testNotchExternalDisplayModesAndThreeCuratedModesStayBounded() {
        let externalScreen = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1415),
            safeAreaTop: 0,
            hardwareNotchWidth: 0
        )

        for mode in NotchShelfMode.allCases {
            for extMode in NotchExternalDisplayMode.allCases {
                let sol = NotchGeometryEngine.solve(
                    screen: externalScreen,
                    request: NotchLayoutRequest(
                        isExpanded: true,
                        isPulsing: false,
                        showSearchField: false,
                        hasInlineQueueBar: false,
                        isHoveringPill: false,
                        shelfMode: mode,
                        externalDisplayMode: extMode,
                        shelfSize: .standard,
                        hideInFullScreen: true,
                        forceShowInFullScreen: false
                    )
                )
                XCTAssertFalse(sol.hasHardwareNotch)
                XCTAssertLessThanOrEqual(sol.panelFrame.width, externalScreen.frame.width)
                XCTAssertGreaterThanOrEqual(sol.shellHeight, 44)
            }
        }
    }

    // MARK: - Rounds 151–200 Regression Tests (v2.1.0)

    @MainActor
    func testClipTextEditingReclassifiesAndPreservesMetadata() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraV210Edit_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let original = store.addTextClip("Plain draft note", sourceAppName: "Notes", isPinned: true)
        store.addTag("important", to: original.id)

        // Edit into a URL -> type reclassifies to .link while preserving ID, pin & tags
        store.updateClipText("https://klipra.app/changelog", for: original.id)
        let asLink = store.clips.first { $0.id == original.id }
        XCTAssertEqual(asLink?.type, .link)
        XCTAssertEqual(asLink?.characterCount, "https://klipra.app/changelog".count)
        XCTAssertEqual(asLink?.isPinned, true)
        XCTAssertEqual(asLink?.tags, ["important"])

        // Edit into a hex color -> type reclassifies to .color with normalized colorHex
        store.updateClipText("#0A84FF", for: original.id)
        let asColor = store.clips.first { $0.id == original.id }
        XCTAssertEqual(asColor?.type, .color)
        XCTAssertEqual(asColor?.colorHex, "#0A84FF")

        // Updating a nonexistent clip ID is a safe no-op
        store.updateClipText("Ghost", for: UUID())
        XCTAssertEqual(store.clips.count, 1)
    }

    @MainActor
    func testPasteQueueRecordingReorderPromotePauseAndClearInvariants() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraV210Queue_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let c1 = store.addTextClip("First item")
        let c2 = store.addTextClip("Second item")
        let c3 = store.addTextClip("Third item")

        store.toggleInPasteQueue(c1)
        store.toggleInPasteQueue(c2)
        store.toggleInPasteQueue(c3)
        XCTAssertEqual(store.pasteQueueIDs, [c1.id, c2.id, c3.id])
        XCTAssertEqual(store.queuePosition(for: c2.id), 2)

        // Reorder and promote
        store.moveQueuedItem(at: 0, by: 1)
        XCTAssertEqual(store.pasteQueueIDs, [c2.id, c1.id, c3.id])
        store.promoteQueuedItemToFront(c3.id)
        XCTAssertEqual(store.pasteQueueIDs, [c3.id, c2.id, c1.id])

        // Reverse, recording & pause flags
        store.reversePasteQueue()
        XCTAssertEqual(store.pasteQueueIDs, [c1.id, c2.id, c3.id])
        store.toggleQueueRecording()
        XCTAssertTrue(store.isQueueRecording)
        store.toggleQueuePause()
        XCTAssertTrue(store.isQueuePaused)

        // Skip head and clear resets every flag cleanly
        store.skipNextQueuedItem()
        XCTAssertEqual(store.pasteQueueIDs, [c2.id, c3.id])
        store.clearPasteQueue()
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
        XCTAssertFalse(store.isQueueRecording)
        XCTAssertFalse(store.isQueuePaused)
        XCTAssertEqual(store.queueSessionCompleted, 0)
    }

    func testUpdateStatusUpToDateTimestampAndAppSettingsFullRoundTrip() throws {
        let checkedDate = Date(timeIntervalSince1970: 1_765_432_100)
        let s1 = UpdateStatus.upToDate(checkedAt: checkedDate)
        let s2 = UpdateStatus.upToDate(checkedAt: checkedDate)
        let s3 = UpdateStatus.upToDate(checkedAt: checkedDate.addingTimeInterval(60))
        XCTAssertEqual(s1, s2)
        XCTAssertNotEqual(s1, s3)
        if case .upToDate(let ts) = s1 {
            XCTAssertEqual(ts.timeIntervalSince1970, checkedDate.timeIntervalSince1970, accuracy: 0.001)
        } else {
            XCTFail("Expected .upToDate case")
        }

        // Full AppSettings round-trip across preferences
        var settings = AppSettings()
        settings.language = .ja
        settings.cardDensity = .compact
        settings.historyLimit = 750
        settings.autoCheckUpdates = false
        settings.notchShelfMode = .wingTabs
        settings.notchVisualStyle = .titanium
        settings.notchExternalDisplayMode = .belowMenuBar
        settings.notchTriggerMode = .hoverInstant
        settings.notchCollapseDelay = .relaxed
        settings.ignoredBundleIDs = ["com.1password.1password", "com.bitwarden.desktop"]

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)
        XCTAssertEqual(decoded.language, .ja)
        XCTAssertEqual(decoded.cardDensity, .compact)
        XCTAssertEqual(decoded.historyLimit, 750)
        XCTAssertEqual(decoded.autoCheckUpdates, false)
        XCTAssertEqual(decoded.notchShelfMode, .wingTabs)
        XCTAssertEqual(decoded.notchVisualStyle, .titanium)
        XCTAssertEqual(decoded.notchExternalDisplayMode, .belowMenuBar)
        XCTAssertEqual(decoded.notchTriggerMode, .hoverInstant)
        XCTAssertEqual(decoded.notchCollapseDelay, .relaxed)
        XCTAssertEqual(decoded.ignoredBundleIDs, ["com.1password.1password", "com.bitwarden.desktop"])
    }

    func testNotchMagneticHoverDragWakeAndDualTrackMotionPresets() {
        // Dual-track curated motion presets
        XCTAssertEqual(NotchAnimationStyle.curatedPrimary, [.silky, .minimal])
        XCTAssertEqual(NotchAnimationStyle.silky.normalizedPrimary, .silky)
        XCTAssertEqual(NotchAnimationStyle.snappy.normalizedPrimary, .silky)
        XCTAssertEqual(NotchAnimationStyle.bouncy.normalizedPrimary, .silky)
        XCTAssertEqual(NotchAnimationStyle.minimal.normalizedPrimary, .minimal)
        XCTAssertTrue(NotchAnimationStyle.minimal.isCrispLinear)
        XCTAssertFalse(NotchAnimationStyle.silky.isCrispLinear)

        // Magnetic Hover Pull gently expands collapsed notch before full hover
        let mbp = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 196
        )
        let idleSol = NotchGeometryEngine.solve(
            screen: mbp,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                isMagneticNear: false,
                shelfMode: .wingTabs,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        let magneticSol = NotchGeometryEngine.solve(
            screen: mbp,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                isMagneticNear: true,
                shelfMode: .wingTabs,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertGreaterThan(magneticSol.shellWidth, idleSol.shellWidth)
        XCTAssertGreaterThan(magneticSol.shellHeight, idleSol.shellHeight)

        // Drag-to-Wake in Wing Tabs dynamically expands height for 3-slot Drop Drawer
        let wingNormal = NotchGeometryEngine.solve(
            screen: mbp,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                isDragWakeActive: false,
                shelfMode: .wingTabs,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        let wingDragWake = NotchGeometryEngine.solve(
            screen: mbp,
            request: NotchLayoutRequest(
                isExpanded: true,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                isDragWakeActive: true,
                shelfMode: .wingTabs,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertGreaterThan(wingDragWake.shellHeight, wingNormal.shellHeight + 30)
    }

    @MainActor
    func testPasteQueueGlobalHotkeyPresetAndToggleMode() throws {
        // Legacy JSON without pasteQueueHotkey defaults cleanly to .ctrlCmdE
        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data(#"{}"#.utf8))
        XCTAssertEqual(legacy.pasteQueueHotkey, .ctrlCmdE)
        XCTAssertEqual(PasteQueueHotkeyPreset.allCases.count, 4)

        // Round-trip every PasteQueueHotkeyPreset
        for preset in PasteQueueHotkeyPreset.allCases {
            var s = AppSettings()
            s.pasteQueueHotkey = preset
            let rt = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
            XCTAssertEqual(rt.pasteQueueHotkey, preset)
            XCTAssertFalse(preset.displayKeys.isEmpty)
            XCTAssertFalse(preset.compactKeys.isEmpty)
        }

        // Toggle Paste Queue Mode: OFF -> ON (recording) -> OFF (stops & clears)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraQueueToggle_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        XCTAssertFalse(store.isQueueRecording)
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)

        // Press 1: starts recording
        store.togglePasteQueueMode()
        XCTAssertTrue(store.isQueueRecording)

        // Enqueue an item while active, then press 2: closes & clears cleanly
        let c1 = store.addTextClip("Queued item")
        XCTAssertEqual(store.pasteQueueIDs, [c1.id])
        store.togglePasteQueueMode()
        XCTAssertFalse(store.isQueueRecording)
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
    }

    func testCustomShortcutsKeyComboFormattingRoundTripAndLegacyMigration() throws {
        // KeyCombo formatting & display/compact symbols
        let optSpace = KeyCombo(keyCode: 49, carbonModifiers: KeyCombo.optionMask)
        XCTAssertEqual(optSpace.displayKeys, "⌥ Space")
        XCTAssertEqual(optSpace.compactKeys, "⌥Space")

        let cmdShiftK = KeyCombo(keyCode: 40, carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask)
        XCTAssertEqual(cmdShiftK.displayKeys, "⇧ ⌘ K")
        XCTAssertEqual(cmdShiftK.compactKeys, "⇧⌘K")

        // Legacy settings JSON without `shortcuts` migrates old presets seamlessly
        let legacyJSON = #"{"timelineHotkey":"optSpace","notchHotkey":"optCmdN","pasteQueueHotkey":"optCmdQ"}"#
        let migrated = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(migrated.shortcuts.toggleTimeline, TimelineHotkeyPreset.optSpace.keyCombo)
        XCTAssertEqual(migrated.shortcuts.toggleNotch, NotchHotkeyPreset.optCmdN.keyCombo)
        XCTAssertEqual(migrated.shortcuts.togglePasteQueue, PasteQueueHotkeyPreset.optCmdQ.keyCombo)
        XCTAssertTrue(migrated.shortcuts.hasCustomizations)

        // Full CustomShortcuts round-trip
        var custom = AppSettings()
        custom.shortcuts.toggleTimeline = optSpace
        custom.shortcuts.quickPreview = cmdShiftK
        custom.shortcuts.quickPasteSlotsModifier = .optCmd
        let rt = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(custom))
        XCTAssertEqual(rt.shortcuts.toggleTimeline, optSpace)
        XCTAssertEqual(rt.shortcuts.quickPreview, cmdShiftK)
        XCTAssertEqual(rt.shortcuts.quickPasteSlotsModifier, .optCmd)
        XCTAssertEqual(rt.shortcuts.allGlobalCombos.count, 4)
    }

    func testNotchShelfModePreviousIsExactInverseOfNext() {
        for mode in NotchShelfMode.allCases {
            XCTAssertEqual(mode.next.previous, mode)
            XCTAssertEqual(mode.previous.next, mode)
        }
        var cursor = NotchShelfMode.allCases[0]
        for _ in NotchShelfMode.allCases {
            cursor = cursor.previous
        }
        XCTAssertEqual(cursor, NotchShelfMode.allCases[0])
    }

    func testKlipraMotionAndShakeEffectContracts() {
        // Reduce-motion variants remain distinct from default springs
        XCTAssertNotEqual(KlipraMotion.snappy(reduceMotion: true), KlipraMotion.snappy(reduceMotion: false))
        XCTAssertNotEqual(KlipraMotion.gentle(reduceMotion: true), KlipraMotion.gentle(reduceMotion: false))
        XCTAssertNotEqual(KlipraMotion.detent(reduceMotion: true), KlipraMotion.detent(reduceMotion: false))

        let size = CGSize(width: 100, height: 24)
        for settled: CGFloat in [0, 1, 2] {
            let transform = KlipraShakeEffect(animatableData: settled).effectValue(size: size)
            XCTAssertEqual(transform.m31, 0, accuracy: 0.0001)
            XCTAssertEqual(transform.m32, 0, accuracy: 0.0001)
        }
        let midCycle = KlipraShakeEffect(amplitude: 6, shakesPerUnit: 3, animatableData: 0.083333).effectValue(size: size)
        XCTAssertGreaterThan(abs(midCycle.m31), 3.0)
    }

    func testKeyComboReverseShiftMatchingAndVisualStylePrevious() {
        let cmdM = KeyCombo(keyCode: kVK_ANSI_M, carbonModifiers: KeyCombo.cmdMask)
        XCTAssertTrue(cmdM.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_M), carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask))
        XCTAssertFalse(cmdM.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_M), carbonModifiers: KeyCombo.cmdMask))
        XCTAssertFalse(cmdM.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_M), carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask | KeyCombo.optionMask))
        XCTAssertFalse(cmdM.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask))
        XCTAssertEqual(cmdM.shiftedCompactKeys, "⇧⌘M")

        let optK = KeyCombo(keyCode: kVK_ANSI_K, carbonModifiers: KeyCombo.optionMask)
        XCTAssertTrue(optK.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: KeyCombo.optionMask | KeyCombo.shiftMask))
        XCTAssertEqual(optK.shiftedCompactKeys, "⌥⇧K")

        let alreadyShifted = KeyCombo(keyCode: kVK_ANSI_M, carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask)
        XCTAssertFalse(alreadyShifted.matchesWithAddedShift(keyCode: UInt32(kVK_ANSI_M), carbonModifiers: KeyCombo.cmdMask | KeyCombo.shiftMask))
        XCTAssertNil(alreadyShifted.shiftedCompactKeys)

        let unmodified = KeyCombo(keyCode: kVK_Space, carbonModifiers: 0)
        XCTAssertFalse(unmodified.matchesWithAddedShift(keyCode: UInt32(kVK_Space), carbonModifiers: KeyCombo.shiftMask))
        XCTAssertNil(unmodified.shiftedCompactKeys)

        for style in NotchVisualStyle.allCases {
            XCTAssertEqual(style.next.previous, style)
            XCTAssertEqual(style.previous.next, style)
        }
    }

    func testClipItemNormalizeTagEdgeCases() {
        XCTAssertEqual(ClipItem.normalizeTag("#My  Tag "), "my-tag")
        XCTAssertEqual(ClipItem.normalizeTag("##Release\tNotes!"), "release-notes")
        XCTAssertEqual(ClipItem.normalizeTag("  api_key  "), "api_key")
        XCTAssertEqual(ClipItem.normalizeTag("a#b#c"), "a-b-c")
        XCTAssertEqual(ClipItem.normalizeTag("   ###---   "), "")
        XCTAssertEqual(ClipItem.normalizeTag("工作 清单"), "工作-清单")
    }

    func testSearchQueryParserNegationAliasesAndFullWidthColon() {
        let q = ParsedSearchQuery.parse("type：code -app：safari tag:#Release -tag:draft -#temp -#ff00aa -is:pinned -is：secret")
        XCTAssertFalse(q.isEmpty)
        XCTAssertEqual(q.requiredType, .code)
        XCTAssertEqual(q.excludedAppFragments, ["safari"])
        XCTAssertEqual(q.requiredTags, ["release"])
        XCTAssertEqual(q.excludedTags, ["draft", "temp"])
        XCTAssertEqual(q.excludedTextTokens, ["#ff00aa"])
        XCTAssertTrue(q.excludePinned)
        XCTAssertTrue(q.excludeSecret)

        let now = Date()
        let passClip = ClipItem(
            type: .code,
            textContent: "let value = 42",
            sourceAppName: "Xcode",
            isPinned: false,
            tags: ["release", "swift"],
            contentHash: "p1"
        )
        let pinnedClip = ClipItem(
            type: .code,
            textContent: "let value = 42",
            sourceAppName: "Xcode",
            isPinned: true,
            tags: ["release"],
            contentHash: "p2"
        )
        let excludedTagClip = ClipItem(
            type: .code,
            textContent: "let value = 42",
            sourceAppName: "Xcode",
            isPinned: false,
            tags: ["release", "draft"],
            contentHash: "p3"
        )
        let secretClip = ClipItem(
            type: .code,
            textContent: "sk-proj-1234567890abcdefghijklmnop",
            sourceAppName: "Xcode",
            isPinned: false,
            tags: ["release"],
            contentHash: "p4"
        )
        let safariClip = ClipItem(
            type: .code,
            textContent: "let value = 42",
            sourceAppName: "Safari",
            isPinned: false,
            tags: ["release"],
            contentHash: "p5"
        )

        XCTAssertTrue(q.matches(passClip, now: now))
        XCTAssertFalse(q.matches(pinnedClip, now: now))
        XCTAssertFalse(q.matches(excludedTagClip, now: now))
        XCTAssertFalse(q.matches(secretClip, now: now))
        XCTAssertFalse(q.matches(safariClip, now: now))
        XCTAssertFalse(ParsedSearchQuery.parse("-is:pin").isEmpty)
        XCTAssertFalse(ParsedSearchQuery.parse("-is:sensitive").isEmpty)
        XCTAssertFalse(ParsedSearchQuery.parse("-tag:archive").isEmpty)
    }

    func testSearchQueryParserSymmetricNegationsAndCurlyQuotes() {
        let q = ParsedSearchQuery.parse("##Release! #release -has:ocr -has：tags -#123 “exact match” -“skip phrase”")
        XCTAssertFalse(q.isEmpty)
        XCTAssertEqual(q.requiredTags, ["release"])
        XCTAssertTrue(q.excludeOCR)
        XCTAssertTrue(q.excludeAnyTag)
        XCTAssertEqual(q.excludedTextTokens, ["#123", "skip phrase"])
        XCTAssertEqual(q.freeTextTokens, ["exact match"])

        let now = Date()
        let noOCR = ClipItem(type: .image, ocrText: "   ", contentHash: "o1")
        let withOCR = ClipItem(type: .image, ocrText: "Invoice 2026", contentHash: "o2")
        let qNoOCR = ParsedSearchQuery.parse("-is:ocr")
        XCTAssertFalse(qNoOCR.isEmpty)
        XCTAssertTrue(qNoOCR.matches(noOCR, now: now))
        XCTAssertFalse(qNoOCR.matches(withOCR, now: now))

        let untagged = ClipItem(type: .text, textContent: "plain", tags: [], contentHash: "t1")
        let tagged = ClipItem(type: .text, textContent: "plain", tags: ["work"], contentHash: "t2")
        let qUntagged = ParsedSearchQuery.parse("-has:tag")
        XCTAssertFalse(qUntagged.isEmpty)
        XCTAssertTrue(qUntagged.matches(untagged, now: now))
        XCTAssertFalse(qUntagged.matches(tagged, now: now))
    }

    func testColorParserAlphaSwiftUIStringAndHueWrap() {
        let translucent = ParsedColor(red: 1.0, green: 0.0, blue: 0.001, alpha: 0.5)
        XCTAssertEqual(translucent.swiftUIString, "Color(red: 1.000, green: 0.000, blue: 0.001, opacity: 0.50)")
        XCTAssertTrue(translucent.hslString.hasPrefix("hsl(0°, "))

        let opaque = ParsedColor(red: 0.0, green: 0.5, blue: 1.0, alpha: 1.0)
        XCTAssertEqual(opaque.swiftUIString, "Color(red: 0.000, green: 0.500, blue: 1.000)")
    }

    func testSnippetTemplateEnginePOSIXNumericFormat() {
        let sample = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01T00:00:00Z
        let expanded = SnippetTemplateEngine.expand("{{date}}|{{date_compact}}|{{time}}", now: sample)
        let parts = expanded.split(separator: "|")
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[0].count, 10)
        XCTAssertEqual(parts[1].count, 8)
        XCTAssertEqual(parts[2].count, 8)
        XCTAssertFalse(expanded.contains("AM") || expanded.contains("PM"))
    }

    func testColorParserRejectsNonFiniteHSLAndOKLCH() {
        XCTAssertNil(ParsedColor.parse("hsl(inf, 50%, 50%)"))
        XCTAssertNil(ParsedColor.parse("hsl(nan, 50%, 50%)"))
        XCTAssertNil(ParsedColor.parse("oklch(50% 0.2 nan)"))
        XCTAssertNil(ParsedColor.parse("oklch(50% 0.2 inf)"))
        XCTAssertEqual(ContentClassifier.classifyText("hsl(inf, 50%, 50%)").type, .text)
    }

    func testSensitiveContentDetectorEnvMultilineQuotedJSONAndLargePEM() {
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("export OPENAI_API_KEY=\"sk-proj-1234567890abcdefghij\";"),
            "API Key"
        )
        XCTAssertEqual(
            SensitiveContentDetector.secretCategory("\"api_key\": \"sk-proj-1234567890abcdefghij\","),
            "API Key"
        )
        let envBlock = """
        APP_ENV=production
        OPENAI_API_KEY="sk-proj-1234567890abcdefghij"
        PORT=8080
        """
        XCTAssertEqual(SensitiveContentDetector.secretCategory(envBlock), "API Key")

        let crlfEnv = "FOO=bar\r\nDATABASE_URL=postgres://admin:secretpass@db.internal:5432/app\r\n"
        XCTAssertEqual(SensitiveContentDetector.secretCategory(crlfEnv), "Connection URI")

        // PEM block preceded by >256 bytes of pkcs12 Bag Attributes in a >8KB export
        let bagHeader = String(repeating: "Bag Attributes: friendlyName=cert\n", count: 20)
        let largePEM = bagHeader
            + "-----BEGIN PRIVATE KEY-----\n"
            + String(repeating: "MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQC\n", count: 180)
            + "-----END PRIVATE KEY-----"
        XCTAssertGreaterThan(largePEM.utf8.count, 8192)
        XCTAssertEqual(SensitiveContentDetector.secretCategory(largePEM), "Private Key")
    }

    func testSmartDataDetectorMathCurlCronJWTAndURLDedup() throws {
        let tiny = try XCTUnwrap(SmartDataDetector.evaluateSimpleMath("1 / 10000000000"))
        XCTAssertNotEqual(tiny.formatted, "0")
        XCTAssertTrue(tiny.formatted.contains("e-10"))

        let huge = try XCTUnwrap(SmartDataDetector.evaluateSimpleMath("2^1000"))
        XCTAssertLessThan(huge.formatted.count, 24)

        let curlSnippet = """
        curl -H 'Origin: https://origin.example.com' \
          -H 'Referer: https://referer.example.com/page' \
          -XPOST 'https://api.klipra.app/v1/items' \
          -d '{"note": "-X DELETE https://ignored.example.com"}'
        """
        let parsedCurl = try XCTUnwrap(SmartDataDetector.parseCurlCommand(curlSnippet))
        XCTAssertEqual(parsedCurl.url, "https://api.klipra.app/v1/items")
        XCTAssertEqual(parsedCurl.method, "POST")
        XCTAssertEqual(parsedCurl.headerCount, 2)
        XCTAssertTrue(parsedCurl.hasBody)

        // Traditional Chinese & Japanese cron localization + non-zero minute preservation
        let zhHantCron = try XCTUnwrap(SmartDataDetector.describeCronExpression("30 */2 * * *", language: .zhHant))
        XCTAssertTrue(zhHantCron.contains("小時") && zhHantCron.contains("30") && zhHantCron.contains("執行"))
        let jaFallback = try XCTUnwrap(SmartDataDetector.describeCronExpression("15 9 1-15 * 1", language: .ja))
        XCTAssertTrue(jaFallback.contains("時") && jaFallback.contains("曜"))

        // Malformed consecutive dots and boolean exp in JWT
        XCTAssertNil(SmartDataDetector.decodeJWT("eyJhbGciOiJIUzI1NiJ9..signature"))
        let boolExpPayload = Data("{\"sub\":\"u1\",\"exp\":true}".utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        let boolExpJWT = try XCTUnwrap(SmartDataDetector.decodeJWT("eyJhbGciOiJIUzI1NiJ9.\(boolExpPayload).sig"))
        XCTAssertNil(boolExpJWT.expiresAt)

        // URL dedup after trailing punctuation trim
        let urls = SmartDataDetector.extractURLs(from: "Visit https://example.com and https://example.com.")
        XCTAssertEqual(urls, ["https://example.com"])

        // CRLF Markdown detection
        XCTAssertTrue(SmartDataDetector.looksLikeMarkdown("Intro\r\n# Heading\r\nBody"))
    }

    func testSearchQueryParserQuotedOperatorsLiteralFullwidthAndNegatedDates() {
        let quotedLiteral = ParsedSearchQuery.parse("\"type：文本\"")
        XCTAssertNil(quotedLiteral.requiredType)
        XCTAssertEqual(quotedLiteral.freeTextTokens, ["type：文本"])

        let emptyNegApp = ParsedSearchQuery.parse("-app:")
        XCTAssertTrue(emptyNegApp.freeTextTokens.isEmpty)
        XCTAssertEqual(emptyNegApp.excludedTextTokens, ["app:"])

        let multiWordApp = ParsedSearchQuery.parse("app:\"Google Chrome\" -app:\"Visual Studio Code\"")
        XCTAssertEqual(multiWordApp.requiredAppFragment, "google chrome")
        XCTAssertEqual(multiWordApp.excludedAppFragments, ["visual studio code"])

        let now = Date()
        let todayClip = ClipItem(type: .text, textContent: "fresh", lastUsedAt: now, contentHash: "d1")
        let oldClip = ClipItem(
            type: .text,
            textContent: "old",
            lastUsedAt: now.addingTimeInterval(-10 * 24 * 3600),
            contentHash: "d2"
        )
        let negToday = ParsedSearchQuery.parse("-is:today")
        XCTAssertFalse(negToday.isEmpty)
        XCTAssertFalse(negToday.matches(todayClip, now: now))
        XCTAssertTrue(negToday.matches(oldClip, now: now))
    }

    func testMediaUtilitiesGrayscalePreservesAlphaRootSVGDimensionsDataURIEscapingAndQRGuard() throws {
        // 4x4 image with transparent left half and opaque red right half
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.clear(CGRect(x: 0, y: 0, width: 4, height: 4))
        ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 2, y: 0, width: 2, height: 4))
        let srcCG = try XCTUnwrap(ctx.makeImage())
        let srcImg = NSImage(cgImage: srcCG, size: NSSize(width: 4, height: 4))

        let grayImg = try XCTUnwrap(MediaUtilities.grayscaleImage(srcImg))
        let grayCG = try XCTUnwrap(grayImg.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var outPixels = [UInt8](repeating: 0, count: 4 * 4 * 4)
        let readCtx = try XCTUnwrap(CGContext(
            data: &outPixels, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        readCtx.setBlendMode(.copy)
        readCtx.draw(grayCG, in: CGRect(x: 0, y: 0, width: 4, height: 4))
        // Top-left transparent pixel must keep alpha == 0
        XCTAssertEqual(outPixels[3], 0)
        // Right-half opaque pixel must keep alpha == 255 and be neutral gray (R == G == B)
        let opaqueOffset = 2 * 4
        XCTAssertEqual(outPixels[opaqueOffset + 3], 255)
        XCTAssertEqual(outPixels[opaqueOffset], outPixels[opaqueOffset + 1])
        XCTAssertEqual(outPixels[opaqueOffset + 1], outPixels[opaqueOffset + 2])

        // Root <svg> only (do not grab child <rect> width/height; reject zero dimensions)
        let childOnlySVG = "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"10\" height=\"20\"/></svg>"
        XCTAssertNil(MediaUtilities.extractSVGDimensions(from: childOnlySVG))
        let zeroSVG = "<svg width=\"0\" height=\"0\"></svg>"
        XCTAssertNil(MediaUtilities.extractSVGDimensions(from: zeroSVG))

        // DataURIPayload HTML/Markdown escaping + O(1) length parity
        let payload = DataURIPayload(mimeType: "image/png", rawBase64: "AAAA", originalByteCount: 3)
        let trickyTitle = "A & <B> \"C\" [D]\r\nE"
        let html = payload.formatted(as: .htmlImg, title: trickyTitle)
        XCTAssertTrue(html.contains("A &amp; &lt;B&gt; &quot;C&quot; [D] E"))
        XCTAssertEqual(html.count, payload.formattedCharacterCount(for: .htmlImg, title: trickyTitle))
        let md = payload.formatted(as: .markdown, title: trickyTitle)
        XCTAssertTrue(md.contains("\\[D\\]"))
        XCTAssertEqual(md.count, payload.formattedCharacterCount(for: .markdown, title: trickyTitle))

        // QR export pixelSize guard
        XCTAssertNil(MediaUtilities.generateExportableQRCodePNG(from: "hello", pixelSize: 96))
        XCTAssertNotNil(MediaUtilities.generateExportableQRCodePNG(from: "hello", pixelSize: 200))
    }

    @MainActor
    func testStorageSanitizedMediaFilenameAndImportBackupPathTraversalDefense() throws {
        XCTAssertNil(StorageManager.sanitizedMediaFilename("../escape.png"))
        XCTAssertNil(StorageManager.sanitizedMediaFilename("sub/file.png"))
        XCTAssertNil(StorageManager.sanitizedMediaFilename(".."))
        XCTAssertNil(StorageManager.sanitizedMediaFilename("."))
        XCTAssertNil(StorageManager.sanitizedMediaFilename(""))
        XCTAssertEqual(StorageManager.sanitizedMediaFilename("abc-123.png"), "abc-123.png")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraTraversalTest_\(UUID().uuidString)", isDirectory: true)
        let storageDir = tempDir.appendingPathComponent("Store", isDirectory: true)
        try FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let victimFile = tempDir.appendingPathComponent("victim.txt")
        try "keep me".write(to: victimFile, atomically: true, encoding: .utf8)

        let maliciousClip = ClipItem(
            type: .image,
            imageFilename: "../../victim.txt",
            thumbnailFilename: "../../victim.txt",
            contentHash: "malicious-traversal-hash"
        )
        let backupURL = tempDir.appendingPathComponent("backup.json")
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(KlipraBackupPayload(collections: [], clips: [maliciousClip]))
        try data.write(to: backupURL)

        let store = ClipboardStore(storage: StorageManager(baseDirectory: storageDir), startMonitors: false)
        let imported = try store.importBackup(from: backupURL)
        XCTAssertEqual(imported, 1)
        let importedClip = try XCTUnwrap(store.clips.first)
        XCTAssertNil(importedClip.imageFilename)
        XCTAssertNil(importedClip.thumbnailFilename)

        store.deleteClip(importedClip)
        store.clearHistory(keepPinned: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: victimFile.path))
    }

    func testSyntaxHighlighterCRLFShebangRustAndMarkdownStripFixes() {
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("FROM alpine\r\nRUN apk add git"), "Dockerfile")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("[package]\r\nname = \"klipra\""), "TOML")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("items:\r\n  - one\r\n  - two"), "YAML")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("#!/usr/bin/env python3\nprint('hi')"), "Python")
        XCTAssertEqual(SyntaxHighlighter.detectLanguage("struct Config { port: u16 }\nfn main() {}"), "Rust")
        XCTAssertEqual(ContentClassifier.classifyText("http://LOCALHOST:3000/api").type, .link)

        let mdInput = """
        # Title
        ***bold italic*** and **bold _nested_** and ![](https://example.com/a.png)
        ```c++
        # keep comment
        - keep bullet
        ```
        """
        let stripped = TextTransformer.transform(mdInput, kind: .stripMarkdown)
        XCTAssertEqual(
            stripped,
            "Title\nbold italic and bold nested and \n# keep comment\n- keep bullet"
        )
    }

    func testNotchFullScreenDetectionOnHardwareNotch() {
        let baseMBP = NotchScreenMetrics(
            frame: NSRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrame: NSRect(x: 0, y: 0, width: 1728, height: 1080),
            safeAreaTop: 37,
            hardwareNotchWidth: 196,
            hasNotchFullScreenWindow: false
        )
        XCTAssertFalse(baseMBP.isLikelyFullScreen)

        var fullScreenMBP = baseMBP
        fullScreenMBP.hasNotchFullScreenWindow = true
        XCTAssertTrue(fullScreenMBP.isLikelyFullScreen)

        let sol = NotchGeometryEngine.solve(
            screen: fullScreenMBP,
            request: NotchLayoutRequest(
                isExpanded: false,
                isPulsing: false,
                showSearchField: false,
                hasInlineQueueBar: false,
                isHoveringPill: false,
                externalDisplayMode: .autoHideEdge,
                shelfSize: .standard,
                hideInFullScreen: true,
                forceShowInFullScreen: false
            )
        )
        XCTAssertTrue(sol.isSuppressedForFullScreen)
        XCTAssertEqual(NotchShelfView.compactBadgeCount(0), "0")
        XCTAssertEqual(NotchShelfView.compactBadgeCount(1042), "1042")
        XCTAssertEqual(NotchShelfView.compactBadgeCount(9999), "9999")
        XCTAssertEqual(NotchShelfView.compactBadgeCount(12_345), "12k")
        XCTAssertEqual(NotchShelfView.compactBadgeCount(1_200_000), "1M")
    }

    func testStorageRestrictsDirectoryAndFilePermissionsAndAsyncThumbnailLoad() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraSecPerm_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = StorageManager(baseDirectory: tempDir)
        let fm = FileManager.default

        func posixMode(_ url: URL) throws -> Int {
            let attrs = try fm.attributesOfItem(atPath: url.path)
            return (attrs[.posixPermissions] as? NSNumber)?.intValue ?? -1
        }

        XCTAssertEqual(try posixMode(storage.baseDirectory), 0o700)
        XCTAssertEqual(try posixMode(storage.mediaDirectory), 0o700)
        XCTAssertEqual(try posixMode(storage.thumbnailsDirectory), 0o700)

        let clip = ClipItem(type: .text, textContent: "secret-check", contentHash: "perm-hash-1")
        storage.saveClips([clip])
        storage.saveClips([clip]) // triggers .bak rotation
        storage.saveSettings(AppSettings())
        storage.saveCollectionsAsync(ClipCollection.defaults)
        storage.waitForPendingWrites()

        XCTAssertEqual(try posixMode(tempDir.appendingPathComponent("clips.json")), 0o600)
        XCTAssertEqual(try posixMode(tempDir.appendingPathComponent("clips.json.bak")), 0o600)
        XCTAssertEqual(try posixMode(tempDir.appendingPathComponent("settings.json")), 0o600)
        XCTAssertEqual(try posixMode(tempDir.appendingPathComponent("collections.json")), 0o600)

        // Verify saved image & thumbnail permissions and async thumbnail decoding path
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 32,
            pixelsHigh: 32,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        let testImage = NSImage(size: NSSize(width: 32, height: 32))
        testImage.addRepresentation(rep)

        let imgID = UUID()
        let saved = try XCTUnwrap(storage.saveImage(testImage, id: imgID))
        XCTAssertEqual(try posixMode(storage.imageURL(for: saved.imageFilename)), 0o600)
        XCTAssertEqual(try posixMode(storage.thumbnailURL(for: saved.thumbnailFilename)), 0o600)

        let imgClip = ClipItem(
            id: imgID,
            type: .image,
            imageFilename: saved.imageFilename,
            thumbnailFilename: saved.thumbnailFilename,
            imageWidth: saved.width,
            imageHeight: saved.height,
            contentHash: "perm-img-1"
        )
        storage.clearImageCaches()
        XCTAssertNil(storage.cachedThumbnail(item: imgClip))
        let asyncThumb = await storage.loadThumbnailAsync(item: imgClip)
        XCTAssertNotNil(asyncThumb)
        XCTAssertNotNil(storage.cachedThumbnail(item: imgClip))
    }

    @MainActor
    func testToastStateIsolationDoesNotBroadcastClipboardStoreObjectWillChange() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraToastIso_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        var storeChangeCount = 0
        var toastChangeCount = 0
        let storeSub = store.objectWillChange.sink { _ in storeChangeCount += 1 }
        let toastSub = store.toastState.objectWillChange.sink { _ in toastChangeCount += 1 }
        defer {
            storeSub.cancel()
            toastSub.cancel()
        }

        store.showToast("Copied")
        XCTAssertEqual(store.toastMessage, "Copied")
        XCTAssertEqual(storeChangeCount, 0, "Toast updates must stay isolated from ClipboardStore observers")
        XCTAssertEqual(toastChangeCount, 1)
    }

    @MainActor
    func testInputArbitratorKeyboardLockAnd3ptPointerUnlock() {
        let arbitrator = KlipraInputArbitrator()
        XCTAssertEqual(arbitrator.mode, .pointer)
        XCTAssertTrue(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 100, y: 100)))

        // Keyboard navigation locks out hover events while the cursor stays stationary or jitters <= 3 pt.
        arbitrator.registerKeyboardNavigation(currentMouseLocation: NSPoint(x: 200, y: 200))
        XCTAssertEqual(arbitrator.mode, .keyboard)
        XCTAssertFalse(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 200, y: 200)))
        XCTAssertFalse(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 202, y: 202))) // hypot = 2.83 <= 3.0
        XCTAssertFalse(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 203, y: 200))) // hypot = 3.00 <= 3.0
        XCTAssertEqual(arbitrator.mode, .keyboard)

        // Real pointer translation > 3 pt unlocks back to `.pointer` mode.
        XCTAssertTrue(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 203.5, y: 200)))
        XCTAssertEqual(arbitrator.mode, .pointer)
        XCTAssertTrue(arbitrator.shouldAcceptPointerHover(currentMouseLocation: NSPoint(x: 203.5, y: 200)))

        // Motion tokens match clipboard utility latency budgets & Reduce Motion contracts
        XCTAssertEqual(KlipraMotion.panelSummonDuration, 0.20, accuracy: 0.001)
        XCTAssertEqual(KlipraMotion.panelCancelDismissDuration, 0.13, accuracy: 0.001)
        XCTAssertLessThan(KlipraMotion.panelCancelDismissDuration, KlipraMotion.panelSummonDuration)
        XCTAssertEqual(KlipraMotion.panelReduceMotionDuration, 0.09, accuracy: 0.001)
        XCTAssertNil(KlipraMotion.selectionSnap(reduceMotion: true))
        XCTAssertNotNil(KlipraMotion.selectionSnap(reduceMotion: false))
        XCTAssertNotEqual(KlipraMotion.structural(reduceMotion: true), KlipraMotion.structural(reduceMotion: false))
        XCTAssertNotEqual(KlipraMotion.tabSlider(reduceMotion: true), KlipraMotion.tabSlider(reduceMotion: false))
    }

    @MainActor
    func testRapidCapturesAndPromotionsAlwaysFocusNewestClip() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraFocusNewest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let notchModel = NotchShelfModel()
        let first = store.addTextClip("Clip 0")
        XCTAssertEqual(store.selectedClipID, first.id)
        notchModel.focusNewlyCapturedClip(first.id, in: store)
        XCTAssertEqual(notchModel.selectedItemID, first.id)

        // Simulate copying 45 clips in succession (exceeding Notch Shelf's 36-item display window)
        var last = first
        for i in 1...45 {
            last = store.addTextClip("Clip \(i)")
            XCTAssertEqual(store.selectedClipID, last.id, "Store selection must track newest clip #\(i)")
            XCTAssertEqual(store.latestCaptureEvent?.clipID, last.id)
            notchModel.focusNewlyCapturedClip(last.id, in: store)
            XCTAssertEqual(notchModel.selectedItemID, last.id, "Notch selection must track newest clip #\(i)")
        }

        // Re-copying an older clip promotes it to the top and focuses it
        let promoted = store.addTextClip("Clip 0")
        XCTAssertEqual(promoted.id, first.id)
        XCTAssertEqual(store.clips.first?.id, first.id)
        XCTAssertEqual(store.selectedClipID, first.id)
        XCTAssertEqual(store.latestCaptureEvent?.clipID, first.id)
        notchModel.focusNewlyCapturedClip(promoted.id, in: store)
        XCTAssertEqual(notchModel.selectedItemID, first.id)

        // Capturing a clip excluded by an active filter must keep selection on a valid visible clip
        let pinnedColor = store.addTextClip("#10B981", isPinned: true)
        store.activeFilter = .pinned
        store.ensureValidSelection()
        XCTAssertEqual(store.selectedClipID, pinnedColor.id)

        let unpinnedText = store.addTextClip("Unpinned note while viewing Pinned")
        XCTAssertEqual(store.latestCaptureEvent?.clipID, unpinnedText.id)
        XCTAssertEqual(store.selectedClipID, pinnedColor.id)

        // Same for Notch Shelf when viewing Pinned tab
        notchModel.activeTab = .pinned
        notchModel.ensureValidSelection(from: store)
        XCTAssertEqual(notchModel.selectedItemID, pinnedColor.id)
        notchModel.focusNewlyCapturedClip(unpinnedText.id, in: store)
        XCTAssertEqual(notchModel.selectedItemID, pinnedColor.id)

        // Deleting a non-first item in Notch Shelf still moves selection to its neighbour
        store.activeFilter = .all
        notchModel.activeTab = .recent
        let beforeDelete = store.clips
        let targetToDelete = beforeDelete[2]
        let expectedNeighbour = beforeDelete[3]
        notchModel.selectItemIfNeeded(targetToDelete.id)
        store.deleteClip(targetToDelete)
        notchModel.ensureValidSelection(from: store, previousClips: beforeDelete)
        XCTAssertEqual(notchModel.selectedItemID, expectedNeighbour.id)
    }

    @MainActor
    func testDeleteNeighbourSelectionFilterSafeUndoAndNotchScrollSync() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraDeleteUndoSync_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(storage: StorageManager(baseDirectory: tempDir), startMonitors: false)
        let notchModel = NotchShelfModel()

        let c0 = store.addTextClip("Item 0")
        let c1 = store.addTextClip("Item 1")
        let c2 = store.addTextClip("Item 2")
        let c3 = store.addTextClip("Item 3")
        let pinned = store.addTextClip("Pinned Anchor", isPinned: true)
        // Order in store.clips (newest first): [pinned, c3, c2, c1, c0]
        XCTAssertEqual(store.filteredClips.map(\.id), [pinned.id, c3.id, c2.id, c1.id, c0.id])

        // 1. Deleting a middle selected clip in Timeline moves selection to the next neighbour (c1), not index 0
        store.selectClipIfNeeded(c2.id)
        store.deleteClip(c2)
        XCTAssertEqual(store.selectedClipID, c1.id)

        // 2. Deleting the trailing selected clip moves selection to its preceding neighbour (c1)
        store.selectClipIfNeeded(c0.id)
        store.deleteClip(c0)
        XCTAssertEqual(store.selectedClipID, c1.id)

        // 3. Undoing an unpinned deletion while filtered to Pinned must keep selection on a visible pinned item
        store.activeFilter = .pinned
        store.ensureValidSelection()
        XCTAssertEqual(store.selectedClipID, pinned.id)
        XCTAssertTrue(store.undoLastDelete()) // restores c0 (unpinned)
        XCTAssertEqual(store.selectedClipID, pinned.id)

        // 4. Undoing while in .all focuses the restored clip directly
        store.activeFilter = .all
        XCTAssertTrue(store.undoLastDelete()) // restores c2
        XCTAssertEqual(store.selectedClipID, c2.id)

        // 5. NotchShelfModel.ensureValidSelectionAndScroll advances scroll tick both on fallback and preserved selection
        notchModel.activeTab = .recent
        notchModel.selectItemIfNeeded(c3.id)
        let tickBeforeTabSwitch = notchModel.selectionScrollTick
        notchModel.activeTab = .pinned
        notchModel.ensureValidSelectionAndScroll(from: store)
        XCTAssertEqual(notchModel.selectedItemID, pinned.id)
        XCTAssertGreaterThan(notchModel.selectionScrollTick, tickBeforeTabSwitch)

        let tickBeforeFilterClear = notchModel.selectionScrollTick
        notchModel.activeTab = .recent
        notchModel.ensureValidSelectionAndScroll(from: store)
        XCTAssertEqual(notchModel.selectedItemID, pinned.id)
        XCTAssertGreaterThan(notchModel.selectionScrollTick, tickBeforeFilterClear)
    }

    @MainActor
    func testOverallPolishFixesQueueResetTransparentThumbnailsMarkdownExportAndTempPathGuard() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraOverallPolish_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = StorageManager(baseDirectory: tempDir)
        let store = ClipboardStore(storage: storage, startMonitors: false)

        // 1. Removing the last queued item via removeFromPasteQueue or toggleInPasteQueue resets paused/progress state
        let q1 = store.addTextClip("Queue One")
        let q2 = store.addTextClip("Queue Two")
        store.toggleInPasteQueue(q1)
        store.toggleInPasteQueue(q2)
        store.toggleQueuePause()
        store.queueSessionCompleted = 2
        XCTAssertTrue(store.isQueuePaused)

        store.removeFromPasteQueue(q1.id)
        XCTAssertTrue(store.isQueuePaused, "Still paused while items remain")
        store.removeFromPasteQueue(q2.id)
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
        XCTAssertFalse(store.isQueuePaused, "Removing last queue item must clear paused state")
        XCTAssertEqual(store.queueSessionCompleted, 0, "Removing last queue item must reset progress")

        store.toggleInPasteQueue(q1)
        store.toggleQueuePause()
        store.queueSessionCompleted = 1
        store.toggleInPasteQueue(q1)
        XCTAssertFalse(store.isQueuePaused)
        XCTAssertEqual(store.queueSessionCompleted, 0)

        // 2. Transparent PNG thumbnail is saved as .png (preserving alpha instead of turning black as JPEG)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let alphaCtx = CGContext(
            data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let alphaCG = alphaCtx.makeImage() else {
            XCTFail("Failed to create alpha CGImage")
            return
        }
        let alphaInfo = try XCTUnwrap(storage.saveImage(NSImage(cgImage: alphaCG, size: NSSize(width: 32, height: 32)), id: UUID()))
        XCTAssertTrue(alphaInfo.thumbnailFilename.hasSuffix("_thumb.png"))

        guard let opaqueCtx = CGContext(
            data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let opaqueCG = opaqueCtx.makeImage() else {
            XCTFail("Failed to create opaque CGImage")
            return
        }
        let opaqueInfo = try XCTUnwrap(storage.saveImage(NSImage(cgImage: opaqueCG, size: NSSize(width: 32, height: 32)), id: UUID()))
        XCTAssertTrue(opaqueInfo.thumbnailFilename.hasSuffix("_thumb.jpg"))

        // 3. Markdown export uses dynamic backtick fences, clean language tags, and angle-bracketed URLs
        let fencedCode = ClipItem(type: .code, textContent: "<div>\n```js\nconsole.log(1)\n```\n</div>", contentHash: "test-fenced")
        let parenLink = ClipItem(type: .link, textContent: "https://en.wikipedia.org/wiki/Swift_(programming_language)", contentHash: "test-link")
        let md = store.buildMarkdownExport(for: [fencedCode, parenLink])
        XCTAssertTrue(md.contains("````html\n") || md.contains("````\n"), "Must widen fence beyond inner triple backticks")
        XCTAssertFalse(md.contains("```html / xml"))
        XCTAssertTrue(md.contains("[https://en.wikipedia.org/wiki/Swift_(programming_language)](<https://en.wikipedia.org/wiki/Swift_(programming_language)>)"))

        // 4. Permanent ~/Pictures/Screenshots paths must not be misclassified as temporary cache files
        XCTAssertFalse(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/Users/alice/Pictures/Screenshots/Screen Shot.png")))
        XCTAssertTrue(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/var/folders/ab/cd/T/clip.png")))
        XCTAssertTrue(ClipboardMonitor.isTemporaryOrCacheImageFile(URL(fileURLWithPath: "/tmp/capture")))

        // 5. Async media deletion evicts cache immediately and removes files once ioQueue drains
        let dummyClip = ClipItem(
            type: .image,
            imageFilename: alphaInfo.imageFilename,
            thumbnailFilename: alphaInfo.thumbnailFilename,
            contentHash: "alpha-test"
        )
        storage.deleteMedia(for: dummyClip)
        XCTAssertNil(storage.cachedThumbnail(item: dummyClip))
        storage.waitForPendingWrites()
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.imageURL(for: alphaInfo.imageFilename).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.thumbnailURL(for: alphaInfo.thumbnailFilename).path))

        // 6. Notch mode tooltip no longer hardcodes "(⌘M)" across any locale
        for lang in [AppLanguage.en, .zhHans, .zhHant, .ja] {
            XCTAssertFalse(L10n.string(.notchCycleModeTooltip, language: lang).contains("⌘M"))
            XCTAssertFalse(L10n.string(.queueCollapseToPill, language: lang).isEmpty)
            XCTAssertFalse(L10n.string(.menuFile, language: lang).isEmpty)
            XCTAssertFalse(L10n.string(.shortcutMultiSelect, language: lang).isEmpty)
        }

        // 7. Deleting the last queued clip via deleteClip / clearHistory resets paused & progress via pasteQueueIDs.didSet
        let q3 = store.addTextClip("Queue Delete Target")
        store.toggleInPasteQueue(q3)
        store.toggleQueuePause()
        store.queueSessionCompleted = 3
        store.deleteClip(q3)
        XCTAssertTrue(store.pasteQueueIDs.isEmpty)
        XCTAssertFalse(store.isQueuePaused)
        XCTAssertEqual(store.queueSessionCompleted, 0)
        XCTAssertNil(store.queueHeadPasteboardChangeCount)

        // 8. Internal clip drag UTType uses the dedicated exported identifier rather than generic public.data
        XCTAssertEqual(ClipCardView.internalClipDragUTType.identifier, ClipCardView.internalClipDragTypeID)
        XCTAssertNotEqual(ClipCardView.internalClipDragUTType, .data)
    }
}
