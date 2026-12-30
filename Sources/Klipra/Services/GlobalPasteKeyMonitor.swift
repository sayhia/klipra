import AppKit
import Carbon
import CoreGraphics
import Foundation

/// Listens for global ⌘V / ⇧⌘V keypresses via a passive CGEventTap so FIFO Paste Queue
/// advances automatically whenever the user presses normal ⌘V in any application.
///
/// The tap is serviced on its own thread. A `.defaultTap` sits in the system's event path: every keystroke in
/// every app waits for the callback to return. On the main run loop that meant typing anywhere stalled whenever
/// Klipra's main thread was busy (image encoding, SwiftUI layout), and a long stall made macOS disable the tap.
/// The callback only reads event fields and hops to the main queue, so it is safe off the main thread.
final class GlobalPasteKeyMonitor {
    static let syntheticEventMagic: Int64 = 0x4B4C5052 // "KLPR"

    /// Guards `eventTap`, which the tap thread reads to re-enable a timed-out tap.
    private let lock = NSLock()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapRunLoop: CFRunLoop?
    private var tapThread: Thread?
    private var stoppedSemaphore: DispatchSemaphore?
    var onCommandVDetected: ((Bool) -> Void)?

    var isRunning: Bool {
        currentTap() != nil
    }

    private func currentTap() -> CFMachPort? {
        lock.lock()
        defer { lock.unlock() }
        return eventTap
    }

    @discardableResult
    func start() -> Bool {
        if let tap = currentTap() {
            if CFMachPortIsValid(tap) {
                CGEvent.tapEnable(tap: tap, enable: true)
                if CGEvent.tapIsEnabled(tap: tap) {
                    return true
                }
            }
            stop()
        }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        // Prefer `.defaultTap` passthrough: requires Accessibility permission alone on macOS 14–27
        // (whereas `.listenOnly` / NSEvent global monitor additionally require Input Monitoring).
        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        )

        guard let tap, let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else { return false }

        lock.lock()
        eventTap = tap
        lock.unlock()
        runLoopSource = source

        var threadRunLoop: CFRunLoop?
        let ready = DispatchSemaphore(value: 0)
        let stopped = DispatchSemaphore(value: 0)
        let thread = Thread {
            defer { stopped.signal() }
            let runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, source, .commonModes)
            threadRunLoop = runLoop
            ready.signal()
            // Returns once `stop()` removes the source and stops this run loop.
            CFRunLoopRun()
        }
        thread.name = "com.local.klipra.paste-key-tap"
        thread.qualityOfService = .userInteractive
        stoppedSemaphore = stopped
        tapThread = thread
        thread.start()
        ready.wait()
        tapRunLoop = threadRunLoop

        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        lock.lock()
        let tap = eventTap
        eventTap = nil
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let runLoop = tapRunLoop {
            if let source = runLoopSource {
                CFRunLoopRemoveSource(runLoop, source, .commonModes)
            }
            CFRunLoopStop(runLoop)
            tapRunLoop = nil
        }
        runLoopSource = nil
        if let tap {
            CFMachPortInvalidate(tap)
        }
        let thread = tapThread
        let stopped = stoppedSemaphore
        tapThread = nil
        stoppedSemaphore = nil
        // Wait for the tap thread to leave CFRunLoopRun() so `eventTapCallback` can never dereference
        // `self` while or after `deinit` runs.
        if let stopped, Thread.current !== thread {
            _ = stopped.wait(timeout: .now() + 1.0)
        }
    }

    deinit {
        stop()
    }

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let monitor = Unmanaged<GlobalPasteKeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()

        // Re-enable automatically if macOS disables the tap due to momentary system load
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = monitor.currentTap() {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        // Ignore synthetic ⌘V events generated by Klipra itself
        if event.getIntegerValueField(.eventSourceUserData) == GlobalPasteKeyMonitor.syntheticEventMagic {
            return Unmanaged.passUnretained(event)
        }

        // Ignore auto-repeat while holding ⌘V down
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
            return Unmanaged.passUnretained(event)
        }

        // Detect V key (kVK_ANSI_V = 9) with Command pressed and without Control/Option
        // (Explicitly ignores Caps Lock, Fn, and NumPad flags!)
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == Int64(kVK_ANSI_V) else {
            return Unmanaged.passUnretained(event)
        }

        let relevantFlags = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate])
        guard relevantFlags == .maskCommand else {
            return Unmanaged.passUnretained(event)
        }
        let hasShift = event.flags.contains(.maskShift)

        DispatchQueue.main.async { [weak monitor] in
            guard let monitor, monitor.isRunning else { return }
            monitor.onCommandVDetected?(hasShift)
        }

        return Unmanaged.passUnretained(event)
    }
}
