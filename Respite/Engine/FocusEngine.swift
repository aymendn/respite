import Foundation
import CoreGraphics
import Observation

// MARK: - Injectable time and idle sources

protocol EngineClock: AnyObject {
    var now: Date { get }
}

final class SystemClock: EngineClock {
    var now: Date { Date() }
}

protocol IdleSource: AnyObject {
    /// Seconds since the last keyboard/mouse/trackpad input.
    var idleSeconds: TimeInterval { get }
}

final class SystemIdleSource: IdleSource {
    /// Debug: launch with `-RespiteDebugNoIdle YES` to ignore idle time (for screenshots).
    private let ignoreIdle = UserDefaults.standard.bool(forKey: "RespiteDebugNoIdle")

    var idleSeconds: TimeInterval {
        if ignoreIdle { return 0 }
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }
}

// MARK: - Model types

enum BreakKind: String, Codable {
    case short, long, custom, preview

    var title: String {
        switch self {
        case .short: "Short"
        case .long: "Long"
        case .custom: "Custom"
        case .preview: "Preview"
        }
    }
}

struct BreakSession: Equatable {
    let kind: BreakKind
    let duration: TimeInterval
    var remaining: TimeInterval

    var elapsed: TimeInterval { duration - remaining }
    var progress: Double { duration > 0 ? min(1, max(0, elapsed / duration)) : 1 }
}

enum EnginePhase: Equatable {
    case focusing
    case onBreak(BreakSession)
    case paused(until: Date?)
}

enum WellnessKind: String, CaseIterable, Identifiable {
    case posture, blink
    var id: String { rawValue }
}

enum EngineEvent: Equatable {
    case headsUp
    case countdown
    case postponed
    case paused
    case resumed
    case naturalBreak
    case breakStarted(BreakSession)
    case breakEnded(BreakSession, completed: Bool)
    case wellness(WellnessKind)
}

enum SkipState: Equatable {
    case hidden
    case locked(progress: Double)
    case skip
    case end
}

// MARK: - Engine

/// The focus → break → focus state machine. No UI in here; views observe it and the
/// coordinator reacts to `onEvent`.
@Observable
final class FocusEngine {
    private(set) var phase: EnginePhase = .focusing
    /// Focused time counted toward the next break.
    private(set) var focusElapsed: TimeInterval = 0
    /// Extra time added by snoozes for the current session.
    private(set) var postponed: TimeInterval = 0
    /// Completed short breaks since the last long one (the pomodoro cycle position).
    private(set) var shortBreaksSinceLong = 0
    /// True while the user has been away from the keyboard and mouse.
    private(set) var isAway = false
    private(set) var today: DayStats
    private(set) var isRunning = false
    /// Paused because "wait after break" is on and a break just ended.
    private(set) var isWaitingAfterBreak = false

    @ObservationIgnored var onEvent: ((EngineEvent) -> Void)?
    @ObservationIgnored let prefs: Preferences
    @ObservationIgnored private let clock: EngineClock
    @ObservationIgnored private let idle: IdleSource
    @ObservationIgnored private var lastTick: Date
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var headsUpFired = false
    @ObservationIgnored private var countdownFired = false
    @ObservationIgnored private var postureElapsed: TimeInterval = 0
    @ObservationIgnored private var blinkElapsed: TimeInterval = 0
    @ObservationIgnored private var ticksSinceSave = 0
    @ObservationIgnored private var phaseBeforePreview: EnginePhase?
    /// Debug speed-up: launch with `-RespiteTimeScale 30` to make time pass 30× faster.
    @ObservationIgnored var timeScale: Double

    static let awaySeconds: TimeInterval = 120
    static let skipUnlockSeconds: TimeInterval = 5
    static let gapSeconds: TimeInterval = 90

    init(prefs: Preferences, clock: EngineClock = SystemClock(), idle: IdleSource = SystemIdleSource()) {
        self.prefs = prefs
        self.clock = clock
        self.idle = idle
        self.lastTick = clock.now
        self.today = DayStats.load(from: prefs.defaults, now: clock.now)
        self.timeScale = max(1, prefs.defaults.double(forKey: "RespiteTimeScale"))
    }

    // MARK: Derived state

    var focusTarget: TimeInterval { prefs.focusDuration + postponed }
    var focusRemaining: TimeInterval { max(0, focusTarget - focusElapsed) }
    var focusProgress: Double { focusTarget > 0 ? min(1, focusElapsed / focusTarget) : 0 }

    var currentBreak: BreakSession? {
        if case .onBreak(let s) = phase { return s }
        return nil
    }
    var isOnBreak: Bool { currentBreak != nil }
    var isPaused: Bool {
        if case .paused = phase { return true }
        return false
    }
    var pausedUntil: Date? {
        if case .paused(let until) = phase { return until }
        return nil
    }

    var nextBreakKind: BreakKind {
        prefs.longBreaksEnabled && shortBreaksSinceLong >= max(1, prefs.longBreakEvery) - 1 ? .long : .short
    }

    func duration(for kind: BreakKind) -> TimeInterval {
        kind == .long ? prefs.longBreakDuration : prefs.shortBreakDuration
    }

    /// nil means unlimited.
    var snoozesRemaining: Int? {
        prefs.snoozesPerDay == 0 ? nil : max(0, prefs.snoozesPerDay - today.snoozes)
    }

    var canSnooze: Bool {
        prefs.skipDifficulty != .hardcore && (snoozesRemaining ?? 1) > 0
    }

    func skipState(for s: BreakSession) -> SkipState {
        if s.kind == .preview { return .skip }
        if prefs.skipDifficulty == .hardcore { return .hidden }
        if prefs.allowEndEarly && s.progress >= 0.75 { return .end }
        switch prefs.skipDifficulty {
        case .casual, .hardcore:
            return .skip
        case .balanced:
            return s.elapsed >= Self.skipUnlockSeconds ? .skip : .locked(progress: s.elapsed / Self.skipUnlockSeconds)
        }
    }

    // MARK: Lifecycle

    func start() {
        guard !isRunning else { return }
        isRunning = true
        lastTick = clock.now
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        save()
    }

    func tick() {
        let now = clock.now
        let raw = now.timeIntervalSince(lastTick)
        lastTick = now
        guard raw > 0 else { return }
        rollDayIfNeeded(now)

        if raw > Self.gapSeconds {
            handleGap(raw)
            return
        }
        let dt = raw * timeScale

        switch phase {
        case .paused(let until):
            if let until, now >= until { resume() }
        case .onBreak(var s):
            s.remaining -= dt
            phase = .onBreak(s)
            if s.remaining <= 0 { finishBreak(completed: true) }
        case .focusing:
            tickFocus(dt)
        }

        ticksSinceSave += 1
        if ticksSinceSave >= 60 { save() }
    }

    // MARK: Actions

    func startBreakNow(kind: BreakKind? = nil) {
        guard !isOnBreak else { return }
        let k = kind ?? nextBreakKind
        if case .focusing = phase, focusElapsed > 60 { today.sessions += 1 }
        beginBreak(kind: k, duration: duration(for: k))
    }

    func startCustomBreak(seconds: TimeInterval) {
        guard !isOnBreak else { return }
        beginBreak(kind: .custom, duration: seconds)
    }

    /// A short demo break that doesn't touch the cycle or stats.
    func startPreviewBreak(seconds: TimeInterval = 12) {
        guard !isOnBreak else { return }
        phaseBeforePreview = phase
        beginBreak(kind: .preview, duration: seconds)
    }

    /// Ends the current break. Counts as completed when the break was nearly over.
    func skipBreak() {
        guard let s = currentBreak else { return }
        let state = skipState(for: s)
        guard state == .skip || state == .end else { return }
        finishBreak(completed: state == .end || s.kind == .preview)
    }

    func postpone(by seconds: TimeInterval, countsAsSnooze: Bool = true) {
        guard case .focusing = phase else { return }
        if countsAsSnooze {
            guard canSnooze else { return }
            today.snoozes += 1
        }
        // Snoozing at zero should still give the full extra time.
        postponed = max(postponed, focusElapsed - prefs.focusDuration) + seconds
        if focusRemaining > TimeInterval(prefs.headsUpLeadSeconds) { headsUpFired = false }
        if focusRemaining > TimeInterval(prefs.countdownSeconds) { countdownFired = false }
        save()
        emit(.postponed)
    }

    func pause(for duration: TimeInterval?) {
        if isOnBreak { finishBreak(completed: false) }
        isWaitingAfterBreak = false
        phase = .paused(until: duration.map { clock.now.addingTimeInterval($0) })
        emit(.paused)
    }

    func resume() {
        guard isPaused else { return }
        isWaitingAfterBreak = false
        phase = .focusing
        lastTick = clock.now
        emit(.resumed)
    }

    /// Start the current focus session over (keeps the cycle position).
    func restartFocus() {
        resetFocus()
    }

    // MARK: Internals

    private func tickFocus(_ dt: TimeInterval) {
        let idleFor = idle.idleSeconds
        if idleFor >= prefs.idleResetSeconds {
            if focusElapsed > 0 { naturalBreak() }
            if !isAway { isAway = true }
            return
        }
        let away = idleFor >= Self.awaySeconds
        if away != isAway { isAway = away }
        if away { return }

        focusElapsed += dt
        today.focusSeconds += dt
        tickWellness(dt)

        let remaining = focusRemaining
        let lead = TimeInterval(prefs.headsUpLeadSeconds)
        if !headsUpFired, prefs.headsUpEnabled, remaining <= lead, focusTarget > lead * 1.5 {
            headsUpFired = true
            emit(.headsUp)
        }
        if !countdownFired, prefs.countdownEnabled, remaining <= TimeInterval(prefs.countdownSeconds), remaining > 0 {
            countdownFired = true
            emit(.countdown)
        }
        if remaining <= 0 {
            today.sessions += 1
            let kind = nextBreakKind
            beginBreak(kind: kind, duration: duration(for: kind))
        }
    }

    private func tickWellness(_ dt: TimeInterval) {
        // Never nudge right before a break.
        guard focusRemaining > 30 else { return }
        if prefs.postureEnabled {
            postureElapsed += dt
            if postureElapsed >= prefs.postureInterval {
                postureElapsed = 0
                // Keep the two reminders from landing back to back.
                blinkElapsed = min(blinkElapsed, max(0, prefs.blinkInterval - 60))
                emit(.wellness(.posture))
                return
            }
        }
        if prefs.blinkEnabled {
            blinkElapsed += dt
            if blinkElapsed >= prefs.blinkInterval {
                blinkElapsed = 0
                emit(.wellness(.blink))
            }
        }
    }

    private func beginBreak(kind: BreakKind, duration: TimeInterval) {
        if kind != .preview {
            today.longestStretch = max(today.longestStretch, focusElapsed)
        }
        let session = BreakSession(kind: kind, duration: duration, remaining: duration)
        phase = .onBreak(session)
        emit(.breakStarted(session))
    }

    private func finishBreak(completed: Bool) {
        guard let s = currentBreak else { return }
        if s.kind == .preview {
            phase = phaseBeforePreview ?? .focusing
            phaseBeforePreview = nil
            lastTick = clock.now
            emit(.breakEnded(s, completed: completed))
            return
        }
        switch s.kind {
        case .short: shortBreaksSinceLong += 1
        case .long: shortBreaksSinceLong = 0
        case .custom, .preview: break
        }
        if completed { today.breaksTaken += 1 } else { today.breaksSkipped += 1 }
        resetFocus()
        postureElapsed = 0
        blinkElapsed = 0
        phase = .focusing
        save()
        emit(.breakEnded(s, completed: completed))
        if prefs.waitAfterBreak && s.kind != .custom {
            isWaitingAfterBreak = true
            phase = .paused(until: nil)
            emit(.paused)
        }
    }

    private func naturalBreak() {
        today.longestStretch = max(today.longestStretch, focusElapsed)
        resetFocus()
        // A long absence is as good as a long break.
        if prefs.idleResetSeconds >= prefs.longBreakDuration { shortBreaksSinceLong = 0 }
        emit(.naturalBreak)
    }

    private func resetFocus() {
        focusElapsed = 0
        postponed = 0
        headsUpFired = false
        countdownFired = false
    }

    /// The Mac slept or the run loop stalled for a long time.
    private func handleGap(_ seconds: TimeInterval) {
        switch phase {
        case .onBreak:
            finishBreak(completed: true)
        case .focusing:
            if seconds >= prefs.idleResetSeconds, focusElapsed > 0 { naturalBreak() }
        case .paused(let until):
            if let until, clock.now >= until { resume() }
        }
    }

    private func rollDayIfNeeded(_ now: Date) {
        let key = DayStats.key(for: now)
        guard key != today.day else { return }
        save()
        today = DayStats(day: key)
        shortBreaksSinceLong = 0
    }

    private func save() {
        today.save(to: prefs.defaults)
        ticksSinceSave = 0
    }

    private func emit(_ event: EngineEvent) {
        onEvent?(event)
    }
}
