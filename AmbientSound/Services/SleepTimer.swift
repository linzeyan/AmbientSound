import Foundation

/// endAt-based sleep timer (moonseal SleepTimer): remaining time derives from
/// a wall-clock deadline instead of a decrementing counter, so UI ticks that
/// get throttled or paused in the background re-sync automatically on the
/// next read.
final class SleepTimer {
    struct Callbacks {
        let fadeOut: (TimeInterval) -> Void
        let stopAll: () -> Void
    }

    private let callbacks: Callbacks
    private let now: () -> Date

    private(set) var endAt: Date?
    private var fadeWorkItem: DispatchWorkItem?
    private var stopWorkItem: DispatchWorkItem?

    var isRunning: Bool { endAt != nil }

    init(callbacks: Callbacks, now: @escaping () -> Date = Date.init) {
        self.callbacks = callbacks
        self.now = now
    }

    func start(totalSec: TimeInterval, fadeOutSec: TimeInterval) {
        cancel()
        let startedAt = now()
        let endAt = startedAt.addingTimeInterval(totalSec)
        self.endAt = endAt

        let fade = DispatchWorkItem { [callbacks] in
            callbacks.fadeOut(fadeOutSec)
        }
        fadeWorkItem = fade
        // Wall deadlines: monotonic time pauses while the device sleeps, but
        // the endAt contract is wall-clock ("stop 30 minutes from now").
        DispatchQueue.main.asyncAfter(
            wallDeadline: .now() + max(0, totalSec - fadeOutSec),
            execute: fade
        )

        let stop = DispatchWorkItem { [weak self, callbacks] in
            callbacks.stopAll()
            self?.endAt = nil
        }
        stopWorkItem = stop
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + max(0, totalSec), execute: stop)
    }

    func cancel() {
        fadeWorkItem?.cancel()
        stopWorkItem?.cancel()
        fadeWorkItem = nil
        stopWorkItem = nil
        endAt = nil
    }

    /// Whole seconds left, clamped at 0.
    func remaining() -> Int {
        guard let endAt else { return 0 }
        return max(0, Int(endAt.timeIntervalSince(now()).rounded(.up)))
    }
}
