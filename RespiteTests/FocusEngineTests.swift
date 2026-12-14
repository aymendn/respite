import Foundation
import Testing
@testable import Respite

final class FakeClock: EngineClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

final class FakeIdle: IdleSource {
    var idleSeconds: TimeInterval = 0
}

@MainActor
struct FocusEngineTests {
    let clock = FakeClock()
    let idle = FakeIdle()
    let prefs: Preferences
    let engine: FocusEngine
    let recorder = Recorder()

    final class Recorder {
        var events: [EngineEvent] = []
    }

    init() {
        let defaults = UserDefaults(suiteName: "respite-tests-\(UUID().uuidString)")!
        prefs = Preferences(defaults: defaults)
        prefs.apply(.pomodoro)
        prefs.postureEnabled = false
        prefs.blinkEnabled = false
        engine = FocusEngine(prefs: prefs, clock: clock, idle: idle)
        let recorder = recorder
        engine.onEvent = { recorder.events.append($0) }
    }

    /// Advance in 1-second ticks, like the real timer.
    func advance(_ seconds: Int) {
        for _ in 0..<seconds {
            clock.now += 1
            engine.tick()
        }
    }

    private var startedBreaks: [BreakSession] {
        recorder.events.compactMap { if case .breakStarted(let s) = $0 { s } else { nil } }
    }

    @Test func focusReachesTargetThenShortBreak() {
        advance(25 * 60)
        #expect(engine.currentBreak?.kind == .short)
        #expect(engine.currentBreak?.duration == 300)
        #expect(engine.today.sessions == 1)
    }

    @Test func headsUpAndCountdownFireBeforeBreak() {
        advance(25 * 60 - 61)
        #expect(!recorder.events.contains(.headsUp))
        advance(1)
        #expect(recorder.events.contains(.headsUp))
        #expect(!recorder.events.contains(.countdown))
        advance(50)
        #expect(recorder.events.contains(.countdown))
    }

    @Test func breakCompletesAndCounts() {
        advance(25 * 60)
        advance(300)
        #expect(engine.phase == .focusing)
        #expect(engine.today.breaksTaken == 1)
        #expect(engine.shortBreaksSinceLong == 1)
        #expect(engine.focusElapsed == 0)
    }

    @Test func pomodoroCycleGivesLongBreakEveryFourth() {
        for _ in 0..<3 {
            advance(25 * 60)
            advance(300)
        }
        #expect(engine.nextBreakKind == .long)
        advance(25 * 60)
        #expect(engine.currentBreak?.kind == .long)
        #expect(engine.currentBreak?.duration == TimeInterval(15 * 60))
        advance(15 * 60)
        #expect(engine.shortBreaksSinceLong == 0)
        #expect(engine.nextBreakKind == .short)
    }

    @Test func snoozeAddsTimeAndUsesAllowance() {
        prefs.snoozesPerDay = 2
        advance(25 * 60 - 30)
        engine.postpone(by: 300)
        #expect(Int(engine.focusRemaining) == 330)
        #expect(engine.snoozesRemaining == 1)
        engine.postpone(by: 60)
        #expect(engine.snoozesRemaining == 0)
        #expect(!engine.canSnooze)
        let before = engine.focusRemaining
        engine.postpone(by: 60)
        #expect(engine.focusRemaining == before)
    }

    @Test func hardcoreBlocksSnoozeAndSkip() {
        prefs.skipDifficulty = .hardcore
        #expect(!engine.canSnooze)
        engine.startBreakNow()
        engine.skipBreak()
        #expect(engine.isOnBreak)
    }

    @Test func balancedSkipUnlocksAfterFiveSeconds() {
        prefs.skipDifficulty = .balanced
        engine.startBreakNow()
        let s = engine.currentBreak!
        if case .locked = engine.skipState(for: s) {} else { Issue.record("expected locked") }
        engine.skipBreak()
        #expect(engine.isOnBreak)
        advance(5)
        #expect(engine.skipState(for: engine.currentBreak!) == .skip)
        engine.skipBreak()
        #expect(!engine.isOnBreak)
        #expect(engine.today.breaksSkipped == 1)
    }

    @Test func endingNearlyDoneBreakCountsAsTaken() {
        prefs.skipDifficulty = .casual
        engine.startBreakNow()
        advance(240)
        #expect(engine.skipState(for: engine.currentBreak!) == .end)
        engine.skipBreak()
        #expect(engine.today.breaksTaken == 1)
    }

    @Test func idleResetsFocus() {
        advance(600)
        idle.idleSeconds = 6 * 60
        advance(1)
        #expect(engine.focusElapsed == 0)
        #expect(recorder.events.contains(.naturalBreak))
    }

    @Test func awayTimeIsNotCounted() {
        advance(100)
        idle.idleSeconds = 150
        advance(30)
        #expect(Int(engine.focusElapsed) == 100)
        #expect(engine.isAway)
    }

    @Test func pauseWithDurationResumes() {
        engine.pause(for: 60)
        advance(30)
        #expect(engine.isPaused)
        #expect(engine.focusElapsed == 0)
        advance(31)
        #expect(!engine.isPaused)
    }

    @Test func previewBreakLeavesCycleAlone() {
        engine.pause(for: nil)
        engine.startPreviewBreak(seconds: 5)
        advance(6)
        #expect(engine.isPaused)
        #expect(engine.today.breaksTaken == 0)
        #expect(engine.shortBreaksSinceLong == 0)
    }

    @Test func wellnessReminders() {
        prefs.blinkEnabled = true
        prefs.blinkMinutes = 5
        advance(5 * 60)
        #expect(recorder.events.contains(.wellness(.blink)))
    }

    @Test func modeSyncDetectsCustom() {
        prefs.focusMinutes = 30
        prefs.syncModeWithRhythm()
        #expect(prefs.mode == .custom)
        prefs.focusMinutes = 25
        prefs.syncModeWithRhythm()
        #expect(prefs.mode == .pomodoro)
    }

    @Test func waitAfterBreakPausesUntilResumed() {
        prefs.waitAfterBreak = true
        advance(25 * 60)
        advance(300)
        #expect(engine.isPaused)
        #expect(engine.isWaitingAfterBreak)
        advance(600)
        #expect(engine.focusElapsed == 0)
        engine.resume()
        #expect(!engine.isWaitingAfterBreak)
        advance(10)
        #expect(Int(engine.focusElapsed) == 10)
    }

    @Test func customBreakDoesNotWait() {
        prefs.waitAfterBreak = true
        engine.startCustomBreak(seconds: 30)
        advance(31)
        #expect(engine.phase == .focusing)
    }

    @Test func eventLogWritesJSONLines() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("respite-log-\(UUID().uuidString)")
        let log = EventLog(directory: dir)
        log.append("app-start", ["mode": "pomodoro"])
        log.append(.breakStarted(BreakSession(kind: .short, duration: 20, remaining: 20)))
        let lines = try String(contentsOf: log.url, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 2)
        let second = try JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any]
        #expect(second?["event"] as? String == "break-started")
        #expect((second?["detail"] as? [String: String])?["kind"] == "short")
        try? FileManager.default.removeItem(at: dir)
    }
}
