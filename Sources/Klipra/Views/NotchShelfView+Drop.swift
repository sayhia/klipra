import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension NotchShelfView {
    // MARK: - Multi-Format Drop Handling (Stash, Queue, or Instant Vision OCR)

    /// - Parameter added: the clip the drop produced. Pass it explicitly: image clips are inserted asynchronously,
    ///   so `store.clips.first` may still be an older clip when this runs.
    func applyPostDropAction(_ action: NotchDropAction, to added: ClipItem) {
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
        // Never re-ingest a clip dragged OUT of Klipra's own Notch Shelf or Timeline.
        if providers.contains(where: { $0.hasItemConformingToTypeIdentifier(ClipCardView.internalClipDragTypeID) }) {
            return false
        }
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !fileProviders.isEmpty {
            let group = DispatchGroup()
            let lock = NSLock()
            // One slot per provider: callbacks finish in any order, but the clip must keep the dragged order
            // (its content hash depends on it, so a shuffled repeat drop would not be recognised as the same).
            var collectedURLs = [URL?](repeating: nil, count: fileProviders.count)

            for (index, provider) in fileProviders.enumerated() {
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
                        collectedURLs[index] = resolved
                        lock.unlock()
                    }
                }
            }

            group.notify(queue: .main) {
                let urls = collectedURLs.compactMap { $0 }
                guard !urls.isEmpty else { return }
                store.addFilesClip(urls, sourceAppName: "Notch Drop") { added in
                    applyPostDropAction(action, to: added)
                }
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
                        store.addImageClip(image, dataHash: hash, isScreenshot: false, sourceAppName: "Notch Drop") { added in
                            applyPostDropAction(action, to: added)
                        }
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
                            let added = store.addTextClip(urlString, sourceAppName: "Notch Drop")
                            applyPostDropAction(action, to: added)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { item, _ in
                    if let text = item as? String {
                        Task { @MainActor in
                            let added = store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action, to: added)
                            notchModel.triggerDropSuccess()
                        }
                    } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            let added = store.addTextClip(text, sourceAppName: "Notch Drop")
                            applyPostDropAction(action, to: added)
                            notchModel.triggerDropSuccess()
                        }
                    }
                }
            }
        }
        return handled
    }
}
