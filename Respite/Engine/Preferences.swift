import Foundation
import CoreGraphics
import Observation

/// A focus/break rhythm.
struct Rhythm: Equatable {
    var focusMinutes: Int
    var shortBreakSeconds: Int
    var longBreakMinutes: Int
    var longBreakEvery: Int
    var longBreaksEnabled: Bool
}

enum FocusMode: String, CaseIterable, Identifiable {
    case pomodoro, eyeCare, deepFocus, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pomodoro: "Pomodoro"
        case .eyeCare: "Eye Care"
        case .deepFocus: "Deep Focus"
        case .custom: "Custom"
        }
    }

    var symbol: String {
        switch self {
        case .pomodoro: "timer"
        case .eyeCare: "sun.horizon.fill"
        case .deepFocus: "scope"
        case .custom: "slider.horizontal.3"
        }
    }

    var blurb: String {
        switch self {
        case .pomodoro: "Focused sprints, real rest between."
        case .eyeCare: "Short, frequent pauses for tired eyes."
        case .deepFocus: "Long stretches, longer recovery."
        case .custom: "Set your own focus and break lengths."
        }
    }

    var preset: Rhythm? {
        switch self {
        case .pomodoro: Rhythm(focusMinutes: 25, shortBreakSeconds: 300, longBreakMinutes: 15, longBreakEvery: 4, longBreaksEnabled: true)
        case .eyeCare: Rhythm(focusMinutes: 20, shortBreakSeconds: 20, longBreakMinutes: 5, longBreakEvery: 3, longBreaksEnabled: true)
        case .deepFocus: Rhythm(focusMinutes: 50, shortBreakSeconds: 600, longBreakMinutes: 20, longBreakEvery: 3, longBreaksEnabled: true)
        case .custom: nil
        }
    }
}

enum SkipDifficulty: String, CaseIterable, Identifiable {
    case casual, balanced, hardcore
    var id: String { rawValue }
    var title: String {
        switch self {
        case .casual: "Casual"
        case .balanced: "Balanced"
        case .hardcore: "Hardcore"
        }
    }
    var detail: String {
        switch self {
        case .casual: "Skip any time"
        case .balanced: "Skip after a short pause"
        case .hardcore: "No skipping"
        }
    }
}

enum MenuBarTimerStyle: String, CaseIterable, Identifiable {
    case remaining, elapsed, iconOnly
    var id: String { rawValue }
    var title: String {
        switch self {
        case .remaining: "Time left"
        case .elapsed: "Time focused"
        case .iconOnly: "Icon only"
        }
    }
}

enum BreakBackground: String, CaseIterable, Identifiable {
    case desktop, aurora, silk, water, drift
    var id: String { rawValue }
    var title: String {
        switch self {
        case .desktop: "Blurred desktop"
        case .aurora: "Aurora"
        case .silk: "Silk"
        case .water: "Water"
        case .drift: "Drift"
        }
    }

    /// Short label for the small preview tiles in Settings.
    var shortTitle: String { self == .desktop ? "Desktop" : title }

    /// The animated scene for this background, if it is one.
    var scene: AmbientScene? {
        switch self {
        case .desktop: nil
        case .aurora: .aurora
        case .silk: .silk
        case .water: .water
        case .drift: .drift
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum ReminderSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var diameter: CGFloat {
        switch self {
        case .small: 60
        case .medium: 78
        case .large: 100
        }
    }
}

/// All user settings, persisted in UserDefaults and observable from SwiftUI.
@Observable
final class Preferences {
    static let shared = Preferences()

    @ObservationIgnored let defaults: UserDefaults

    var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") } }

    // Rhythm
    var mode: FocusMode { didSet { defaults.set(mode.rawValue, forKey: "mode") } }
    var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: "focusMinutes") } }
    var shortBreakSeconds: Int { didSet { defaults.set(shortBreakSeconds, forKey: "shortBreakSeconds") } }
    var longBreakMinutes: Int { didSet { defaults.set(longBreakMinutes, forKey: "longBreakMinutes") } }
    var longBreakEvery: Int { didSet { defaults.set(longBreakEvery, forKey: "longBreakEvery") } }
    var longBreaksEnabled: Bool { didSet { defaults.set(longBreaksEnabled, forKey: "longBreaksEnabled") } }

    // Enforcement
    var skipDifficulty: SkipDifficulty { didSet { defaults.set(skipDifficulty.rawValue, forKey: "skipDifficulty") } }
    /// 0 means no limit.
    var snoozesPerDay: Int { didSet { defaults.set(snoozesPerDay, forKey: "snoozesPerDay") } }
    var allowEndEarly: Bool { didSet { defaults.set(allowEndEarly, forKey: "allowEndEarly") } }
    /// After a break, wait for the user to start the next session instead of starting it automatically.
    var waitAfterBreak: Bool { didSet { defaults.set(waitAfterBreak, forKey: "waitAfterBreak") } }

    // Alerts
    var headsUpEnabled: Bool { didSet { defaults.set(headsUpEnabled, forKey: "headsUpEnabled") } }
    var headsUpLeadSeconds: Int { didSet { defaults.set(headsUpLeadSeconds, forKey: "headsUpLeadSeconds") } }
    var headsUpVisibleSeconds: Int { didSet { defaults.set(headsUpVisibleSeconds, forKey: "headsUpVisibleSeconds") } }
    var countdownEnabled: Bool { didSet { defaults.set(countdownEnabled, forKey: "countdownEnabled") } }
    var countdownSeconds: Int { didSet { defaults.set(countdownSeconds, forKey: "countdownSeconds") } }

    // Wellness
    var postureEnabled: Bool { didSet { defaults.set(postureEnabled, forKey: "postureEnabled") } }
    var postureMinutes: Int { didSet { defaults.set(postureMinutes, forKey: "postureMinutes") } }
    var blinkEnabled: Bool { didSet { defaults.set(blinkEnabled, forKey: "blinkEnabled") } }
    var blinkMinutes: Int { didSet { defaults.set(blinkMinutes, forKey: "blinkMinutes") } }
    var reminderSize: ReminderSize { didSet { defaults.set(reminderSize.rawValue, forKey: "reminderSize") } }
    /// 0...8, row-major from the top-left of the screen.
    var reminderPosition: Int { didSet { defaults.set(reminderPosition, forKey: "reminderPosition") } }

    // Appearance & sound
    var appearance: AppAppearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var appColor: AppColor { didSet { defaults.set(appColor.rawValue, forKey: "appColor") } }
    var menuBarStyle: MenuBarTimerStyle { didSet { defaults.set(menuBarStyle.rawValue, forKey: "menuBarStyle") } }
    var breakBackground: BreakBackground { didSet { defaults.set(breakBackground.rawValue, forKey: "breakBackground") } }
    var soundsEnabled: Bool { didSet { defaults.set(soundsEnabled, forKey: "soundsEnabled") } }
    var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    var idleResetMinutes: Int { didSet { defaults.set(idleResetMinutes, forKey: "idleResetMinutes") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func int(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func string(_ key: String) -> String { defaults.string(forKey: key) ?? "" }

        let pomodoro = FocusMode.pomodoro.preset!
        hasCompletedOnboarding = bool("hasCompletedOnboarding", false)
        mode = FocusMode(rawValue: string("mode")) ?? .pomodoro
        focusMinutes = int("focusMinutes", pomodoro.focusMinutes)
        shortBreakSeconds = int("shortBreakSeconds", pomodoro.shortBreakSeconds)
        longBreakMinutes = int("longBreakMinutes", pomodoro.longBreakMinutes)
        longBreakEvery = int("longBreakEvery", pomodoro.longBreakEvery)
        longBreaksEnabled = bool("longBreaksEnabled", pomodoro.longBreaksEnabled)

        skipDifficulty = SkipDifficulty(rawValue: string("skipDifficulty")) ?? .balanced
        snoozesPerDay = int("snoozesPerDay", 5)
        allowEndEarly = bool("allowEndEarly", true)
        waitAfterBreak = bool("waitAfterBreak", false)

        headsUpEnabled = bool("headsUpEnabled", true)
        headsUpLeadSeconds = int("headsUpLeadSeconds", 60)
        headsUpVisibleSeconds = int("headsUpVisibleSeconds", 10)
        countdownEnabled = bool("countdownEnabled", true)
        countdownSeconds = int("countdownSeconds", 10)

        postureEnabled = bool("postureEnabled", true)
        postureMinutes = int("postureMinutes", 20)
        blinkEnabled = bool("blinkEnabled", true)
        blinkMinutes = int("blinkMinutes", 10)
        reminderSize = ReminderSize(rawValue: string("reminderSize")) ?? .medium
        reminderPosition = int("reminderPosition", 1)

        appearance = AppAppearance(rawValue: string("appearance")) ?? .system
        appColor = AppColor(rawValue: string("appColor")) ?? .aurora
        menuBarStyle = MenuBarTimerStyle(rawValue: string("menuBarStyle")) ?? .remaining
        breakBackground = BreakBackground(rawValue: string("breakBackground"))
            ?? (CGPreflightScreenCaptureAccess() ? .desktop : .aurora)
        soundsEnabled = bool("soundsEnabled", true)
        volume = defaults.object(forKey: "volume") as? Double ?? 0.6
        idleResetMinutes = int("idleResetMinutes", 5)
    }

    // MARK: Derived values

    /// What a break actually shows: "Blurred desktop" needs Screen Recording; without it, Aurora.
    var effectiveBreakBackground: BreakBackground {
        breakBackground == .desktop && !CGPreflightScreenCaptureAccess() ? .aurora : breakBackground
    }

    var focusDuration: TimeInterval { TimeInterval(max(1, focusMinutes) * 60) }
    var shortBreakDuration: TimeInterval { TimeInterval(max(5, shortBreakSeconds)) }
    var longBreakDuration: TimeInterval { TimeInterval(max(1, longBreakMinutes) * 60) }
    var postureInterval: TimeInterval { TimeInterval(max(1, postureMinutes) * 60) }
    var blinkInterval: TimeInterval { TimeInterval(max(1, blinkMinutes) * 60) }
    var idleResetSeconds: TimeInterval { TimeInterval(max(1, idleResetMinutes) * 60) }

    var rhythm: Rhythm {
        Rhythm(focusMinutes: focusMinutes, shortBreakSeconds: shortBreakSeconds, longBreakMinutes: longBreakMinutes,
               longBreakEvery: longBreakEvery, longBreaksEnabled: longBreaksEnabled)
    }

    func apply(_ newMode: FocusMode) {
        mode = newMode
        guard let r = newMode.preset else { return }
        focusMinutes = r.focusMinutes
        shortBreakSeconds = r.shortBreakSeconds
        longBreakMinutes = r.longBreakMinutes
        longBreakEvery = r.longBreakEvery
        longBreaksEnabled = r.longBreaksEnabled
    }

    /// After a manual change, show the preset it matches, or Custom.
    func syncModeWithRhythm() {
        let current = rhythm
        mode = FocusMode.allCases.first { $0.preset == current } ?? .custom
    }

    /// Plain-language summary, e.g. "25 min focus · 5 min break".
    static func summary(_ r: Rhythm) -> String {
        "\(r.focusMinutes) min focus · \(TimeFormat.words(TimeInterval(r.shortBreakSeconds))) break"
    }
}
