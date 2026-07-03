import Foundation
import Combine

/// Sleep-timer state (moonseal timerStore): the SleepTimer owns the deadline;
/// this store just ticks the countdown for the UI and wires the fade/stop
/// callbacks into AudioStore.
@MainActor
final class TimerStore: ObservableObject {
    @Published private(set) var remainingSec = 0
    @Published private(set) var running = false

    private var timer: SleepTimer!
    private var tick: Timer?
    private let settingsStore: SettingsStore

    init(audioStore: AudioStore, settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
        timer = SleepTimer(callbacks: .init(
            fadeOut: { [weak audioStore] seconds in
                audioStore?.masterFadeOut(seconds)
            },
            stopAll: { [weak audioStore, weak self] in
                audioStore?.stopAll(fadeSec: 0)
                self?.finish()
            }
        ))
    }

    func start(totalMin: Int) {
        timer.start(
            totalSec: TimeInterval(totalMin * 60),
            fadeOutSec: settingsStore.settings.fadeOutOnTimerSec
        )
        running = true
        remainingSec = timer.remaining()
        startTick()
    }

    func cancel() {
        timer.cancel()
        finish()
    }

    private func finish() {
        running = false
        remainingSec = 0
        stopTick()
    }

    private func startTick() {
        stopTick()
        // 0.5 s keeps the seconds display honest; remaining() re-derives from
        // endAt, so a throttled tick can never drift.
        let tick = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                remainingSec = timer.remaining()
                if remainingSec == 0 && running && !timer.isRunning {
                    finish()
                }
            }
        }
        RunLoop.main.add(tick, forMode: .common)
        self.tick = tick
    }

    private func stopTick() {
        tick?.invalidate()
        tick = nil
    }
}
