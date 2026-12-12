import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Multi-Format Drop Handling (Stash, Queue, or Instant Vision OCR)

    func applyPostDropAction(_ action: NotchDropAction) {
        guard let added = store.clips.first else { return }
        switch action {
        case .stash:
            break
        case .queue:
            if store.queuePosition(for: added.id) == nil {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(motionAnim) {
                    store.toggleInPasteQueue(added)
                }
            }
        case .ocr:
            if let filename = added.imageFilename {
                let imageURL = store.storage.imageURL(for: filename)
                Task {
                    if let recognized = await OCRService.recognizeText(in: imageURL), !recognized.isEmpty {
                        store.updateOCRText(recognized, for: added.id)
                        copyInspectorText(recognized)
                    }
                }
            }
        }
    }

    func handleDrop(providers: [NSItemProvider], action: NotchDropAction = .stash) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !fileProviders.isEmpty {
            let group = DispatchGroup()
            let lock = NSLock()
            var collectedURLs: [URL] = []

            for provider in fileProviders {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    let resolved: URL?
                    if let data = item as? Data {
                        resolved = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolved = url
                    } else {
                        resolved = nil
                    }
                    if let resolved {
                        lock.lock()
                        collectedURLs.append(resolved)
                        lock.unlock()
                    }
                }
            }

            group.notify(queue: .main) {
                guard !collectedURLs.isEmpty else { return }
                store.addFilesClip(collectedURLs, sourceAppName: "Notch Drop")
                applyPostDropAction(action)
                notchModel.triggerDropSuccess()
            }
            return true
        }

        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handled = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data, let image = NSImage(data: data) else { return }
                    let hash = ContentClassifier.sha256Hex(data)
                    Task { @MainActor in
                        store.addImageClip(image, dataHash: hash, isScreenshot: false, sourceAppName: "Notch Drop")
                        applyPostDropAction(action)
                        notchModel.triggerDropSuccess()
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    } else {
                        resolvedURL = nil
                    }
                    if let urlString = resolvedURL?.absoluteString, !urlString.isEmpty {
                        Task { @MainActor in
                            store.addTextClip(urlString, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { item, _ in
                    if let text = item as? String {
                        Task { @MainActor in
                            store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            }
        }
        return handled
    }
}
