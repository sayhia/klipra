import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension ClipboardStore {
    // MARK: - Sequential Paste Queue (FIFO)

    var queuedClips: [ClipItem] {
        if let cached = queuedClipsCache,
           cached.revision == clipsRevision,
           cached.queueIDs == pasteQueueIDs {
            return cached.items
        }
        let items = pasteQueueIDs.compactMap { clip(withID: $0) }
        queuedClipsCache = (clipsRevision, pasteQueueIDs, items)
        return items
    }

    func queuePosition(for itemID: UUID) -> Int? {
        pasteQueuePositionMap[itemID]
    }

    func toggleInPasteQueue(_ item: ClipItem) {
        if let pos = pasteQueuePositionMap[item.id] {
            pasteQueueIDs.remove(at: pos - 1)
            if pasteQueueIDs.isEmpty {
                isQueuePaused = false
                queueSessionCompleted = 0
            } else {
                primePasteboardWithQueueHead()
            }
            showToast(t(.toastRemovedFromQueue))
        } else {
            pasteQueueIDs.append(item.id)
            primePasteboardWithQueueHead()
            showToast(tf(.toastAddedToQueue, pasteQueueIDs.count))
        }
    }

    func removeFromPasteQueue(_ itemID: UUID) {
        let wasHead = pasteQueueIDs.first == itemID
        pasteQueueIDs.removeAll { $0 == itemID }
        if pasteQueueIDs.isEmpty {
            isQueuePaused = false
            queueSessionCompleted = 0
        } else if wasHead {
            primePasteboardWithQueueHead()
        }
    }

    func moveQueuedItem(at index: Int, by delta: Int) {
        let target = index + delta
        guard index >= 0, index < pasteQueueIDs.count,
              target >= 0, target < pasteQueueIDs.count,
              target != index else { return }
        var updated = pasteQueueIDs
        let moved = updated.remove(at: index)
        updated.insert(moved, at: target)
        pasteQueueIDs = updated
        if index == 0 || target == 0 {
            primePasteboardWithQueueHead()
        }
    }

    func promoteQueuedItemToFront(_ itemID: UUID) {
        guard let pos = pasteQueuePositionMap[itemID], pos > 1 else { return }
        var updated = pasteQueueIDs
        let id = updated.remove(at: pos - 1)
        updated.insert(id, at: 0)
        pasteQueueIDs = updated
        primePasteboardWithQueueHead()
    }

    func skipNextQueuedItem() {
        guard !pasteQueueIDs.isEmpty else { return }
        pasteQueueIDs.removeFirst()
        if pasteQueueIDs.isEmpty {
            isQueueRecording = false
            isQueuePaused = false
            queueSessionCompleted = 0
            showToast(t(.toastQueueCleared))
        } else {
            primePasteboardWithQueueHead()
        }
    }

    func reversePasteQueue() {
        guard pasteQueueIDs.count > 1 else { return }
        pasteQueueIDs.reverse()
        primePasteboardWithQueueHead()
    }

    func toggleQueueRecording() {
        isQueueRecording.toggle()
        if isQueueRecording && !pasteQueueIDs.isEmpty {
            primePasteboardWithQueueHead()
        }
        showToast(t(isQueueRecording ? .toastQueueRecordingOn : .toastQueueRecordingOff))
    }

    /// One-key global toggle: starts FIFO Paste Queue when idle, or closes & clears it cleanly when active.
    func togglePasteQueueMode() {
        if isQueueRecording || !pasteQueueIDs.isEmpty {
            clearPasteQueue()
        } else {
            toggleQueueRecording()
        }
    }

    func clearPasteQueue() {
        // Always bump epoch so any in-flight background image save captured before cancelling cannot resurrect the queue.
        queueSessionEpoch &+= 1
        if !pasteQueueIDs.isEmpty { pasteQueueIDs.removeAll() }
        if isQueueRecording { isQueueRecording = false }
        if isQueuePaused { isQueuePaused = false }
        if queueSessionCompleted != 0 { queueSessionCompleted = 0 }
        showToast(t(.toastQueueCleared))
    }

    func toggleQueuePause() {
        isQueuePaused.toggle()
        if !isQueuePaused {
            primePasteboardWithQueueHead()
        }
    }

    @discardableResult
    func copyAllRemainingQueuedItemsMerged() -> Bool {
        let items = queuedClips
        guard !items.isEmpty else { return false }
        let pieces: [String] = items.compactMap { clip in
            if let text = clip.textContent, !text.isEmpty { return text }
            if let ocr = clip.ocrText, !ocr.isEmpty { return ocr }
            if let paths = clip.filePaths, !paths.isEmpty { return paths.joined(separator: "\n") }
            return clip.displayTitle
        }
        guard !pieces.isEmpty else { return false }
        let merged = pieces.joined(separator: "\n")
        monitor.suppressNextCapture()
        PasteService.copyRawString(merged)
        monitor.suppressNextCapture()
        showToast(tf(.toastQueueMergedCopied, items.count))
        return true
    }


    /// Writes the current FIFO head (#1) onto NSPasteboard so pressing normal ⌘V pastes #1 immediately.
    func primePasteboardWithQueueHead() {
        guard monitorsEnabled, !isQueuePaused else { return }
        guard let headClip = queuedClips.first else { return }
        monitor.suppressNextCapture()
        let wrote = PasteService.copyToPasteboard(
            item: headClip,
            storage: storage,
            asPlainText: settings.pasteAsPlainTextByDefault
        )
        monitor.suppressNextCapture()
        queueHeadPasteboardChangeCount = wrote ? NSPasteboard.general.changeCount : nil
        if wrote {
            suppressQueueAdvanceUntil = .distantPast
        }
    }

    func retryQueueCommandVMonitor() {
        syncQueueCommandVMonitor()
    }

    func syncQueueCommandVMonitor() {
        guard monitorsEnabled else { return }
        if pasteQueueIDs.isEmpty || isQueuePaused {
            queuePasteKeyMonitor.stop()
            queueMonitorRetryTimer?.invalidate()
            queueMonitorRetryTimer = nil
            isQueueCommandVMonitorActive = false
            return
        }

        let started = queuePasteKeyMonitor.start()
        isQueueCommandVMonitorActive = started

        if started {
            queueMonitorRetryTimer?.invalidate()
            queueMonitorRetryTimer = nil
        } else if queueMonitorRetryTimer == nil {
            // Auto-retry every 1.5s so granting Accessibility takes effect immediately without restarting
            let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.syncQueueCommandVMonitor()
                }
            }
            timer.tolerance = 0.25
            RunLoop.main.add(timer, forMode: .common)
            queueMonitorRetryTimer = timer
        }
    }

    private func isGlobalShortcutConflictForCommandV(hasShift: Bool) -> Bool {
        let targetModifiers: UInt32 = hasShift ? (KeyCombo.cmdMask | KeyCombo.shiftMask) : KeyCombo.cmdMask
        return settings.shortcuts.allGlobalCombos.contains {
            $0.keyCode == UInt32(kVK_ANSI_V) && $0.carbonModifiers == targetModifiers
        }
    }

    func handleExternalCommandV(hasShift: Bool = false) {
        // Ignore ⌘V typed inside Klipra's own windows (e.g. search bar / snippet editor)
        guard !NSApp.isActive else { return }
        guard !isQueuePaused, let expectedHeadID = pasteQueueIDs.first else { return }
        // Do not advance the queue when the user pressed a global Klipra hotkey bound to ⇧⌘V / ⌘V.
        guard !isGlobalShortcutConflictForCommandV(hasShift: hasShift) else { return }
        // Only count this ⌘V as "pasted the queue head" if the clipboard still holds the head we loaded.
        // Otherwise the user copied or pasted something else in between, and the queue must not skip items.
        guard let headChangeCount = queueHeadPasteboardChangeCount,
              NSPasteboard.general.changeCount == headChangeCount else { return }
        let now = Date()
        guard now >= suppressQueueAdvanceUntil else { return }
        guard now.timeIntervalSince(lastExternalQueuePasteAt) >= 0.16 else { return }
        lastExternalQueuePasteAt = now

        // Allow the target app 0.12s to finish reading #1 from NSPasteboard before loading #2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, !self.isQueuePaused, self.pasteQueueIDs.first == expectedHeadID else { return }
            self.advanceQueueAfterExternalPaste()
        }
    }

    @discardableResult
    func advanceQueueAfterExternalPaste() -> Bool {
        while let poppedID = pasteQueueIDs.first {
            pasteQueueIDs.removeFirst()
            if let idx = clips.firstIndex(where: { $0.id == poppedID }) {
                clips[idx].lastUsedAt = Date()
                queueSessionCompleted += 1
                persistClips()

                // Optional auto-Tab / auto-Enter after paste for rapid form filling
                if queueAfterPasteKey != .none && monitorsEnabled {
                    let keyCode: CGKeyCode = queueAfterPasteKey == .tab ? 48 : 36
                    PasteService.simulateKeyAfterModifierRelease(keyCode: keyCode, initialDelay: 0.04)
                }

                let remaining = pasteQueueIDs.count
                if remaining > 0 {
                    primePasteboardWithQueueHead()
                    showToast(tf(.toastQueuePastedRemaining, remaining))
                } else {
                    isQueueRecording = false
                    isQueuePaused = false
                    queueSessionCompleted = 0
                    showToast(t(.toastQueueCompleted))
                }
                return true
            }
        }
        isQueueRecording = false
        isQueuePaused = false
        queueSessionCompleted = 0
        return false
    }

    @discardableResult
    func pasteNextFromQueue() -> Bool {
        // Drop any stale IDs no longer in clips
        while let nextID = pasteQueueIDs.first {
            pasteQueueIDs.removeFirst()
            if let clip = clip(withID: nextID) {
                var primedChangeCount: Int?
                let outcome = pasteClip(
                    clip,
                    suppressFallbackToast: true,
                    onDirectPastePosted: { [weak self] in
                        guard let self else { return }
                        if self.queueAfterPasteKey != .none && self.monitorsEnabled {
                            let keyCode: CGKeyCode = self.queueAfterPasteKey == .tab ? 48 : 36
                            PasteService.simulateKeyAfterModifierRelease(keyCode: keyCode, initialDelay: 0.08)
                        }
                        // Prime #2 only AFTER synthetic ⌘V for #1 has actually been posted, and only if
                        // the user has not copied something else in the meantime.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                            guard let self,
                                  !self.pasteQueueIDs.isEmpty,
                                  let expected = primedChangeCount,
                                  NSPasteboard.general.changeCount == expected else { return }
                            self.primePasteboardWithQueueHead()
                        }
                    }
                )
                if outcome == .failed {
                    continue
                }
                primedChangeCount = NSPasteboard.general.changeCount
                queueSessionCompleted += 1
                let remaining = pasteQueueIDs.count
                if remaining == 0 {
                    isQueueRecording = false
                    isQueuePaused = false
                    queueSessionCompleted = 0
                }

                switch outcome {
                case .pastedDirectly:
                    if remaining > 0 {
                        showToast(tf(.toastQueuePastedRemaining, remaining))
                    } else {
                        showToast(t(.toastQueueCompleted))
                    }
                case .copiedOnly:
                    if remaining > 0 {
                        showToast(tf(.toastQueueCopiedRemaining, remaining))
                    } else {
                        showToast(t(.toastQueueCopiedCompleted))
                    }
                case .failed:
                    break
                }
                return true
            }
        }
        isQueueRecording = false
        isQueuePaused = false
        queueSessionCompleted = 0
        showToast(t(.toastQueueEmpty))
        return false
    }

}
