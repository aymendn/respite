import AppKit
import SwiftUI

/// Owns the engine and every window controller, and routes engine events to the UI.
final class AppCoordinator {
    let prefs: Preferences
    let engine: FocusEngine
    let sounds: SoundPlayer

    private(set) lazy var breaks = BreakWindowManager(coordinator: self)
    private lazy var headsUp = HeadsUpController(coordinator: self)
    private lazy var countdown = CursorCountdownController(coordinator: self)
    private lazy var wellness = WellnessOrbController(coordinator: self)
    private lazy var quickLook = QuickLookPanelController(coordinator: self)
    private var statusItem: StatusItemController?
    private var onboarding: OnboardingWindowController?
    private var settings: SettingsWindowController?
    private var observers: [NSObjectProtocol] = []

    init(prefs: Preferences = .shared) {
        self.prefs = prefs
        self.engine = FocusEngine(prefs: prefs)
        self.sounds = SoundPlayer(prefs: prefs)
    }

    func launch() {
        statusItem = StatusItemController(engine: engine, prefs: prefs) { [weak self] button in
            self?.quickLook.toggle(below: button)
        }
        engine.onEvent = { [weak self] event in
            EventLog.shared.append(event)
            self?.handle(event)
        }
        EventLog.shared.append("app-start", ["mode": prefs.mode.rawValue,
                                             "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"])

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.breaks.reconcileScreens() }
        })

        applyAppearance()
        engine.start()
        if !prefs.hasCompletedOnboarding {
            engine.pause(for: nil)
            showOnboarding()
        }
        runDebugShowIfRequested()
    }

    /// Development aid: `-RespiteDebugShow quicklook|posture|blink|headsup|countdown|break|longbreak`
    /// opens that surface right after launch, so it can be checked without clicking through.
    private func runDebugShowIfRequested() {
        guard let what = UserDefaults.standard.string(forKey: "RespiteDebugShow") else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            switch what {
            case "quicklook": if let button = statusItem?.button { quickLook.open(below: button) }
            case "posture": wellness.show(.posture)
            case "blink": wellness.show(.blink)
            case "headsup": headsUp.show()
            case "countdown": countdown.show()
            case "break": engine.startCustomBreak(seconds: 20)
            case "longbreak": engine.startBreakNow(kind: .long)
            case "settings": openSettings()
            default: break
            }
        }
    }

    /// Light, dark, or follow the system: applies to every Respite window, panel and break screen.
    private func applyAppearance() {
        withObservationTracking {
            switch prefs.appearance {
            case .system: NSApp.appearance = nil
            case .light: NSApp.appearance = NSAppearance(named: .aqua)
            case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.applyAppearance() }
        }
    }

    // MARK: URL commands

    /// `respite://` commands, for Shortcuts, Raycast, scripts or Terminal (idea from TomatoBar):
    /// `open respite://start-break`, `respite://skip-break`, `respite://pause?minutes=30`,
    /// `respite://resume`, `respite://toggle-pause`, `respite://restart`, `respite://settings`.
    func handle(url: URL) {
        guard url.scheme?.lowercased() == "respite" else { return }
        let command = (url.host ?? url.path).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let minutes = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "minutes" }?.value.flatMap(Double.init)
        EventLog.shared.append("url-command", ["command": command])
        switch command {
        case "start-break": engine.startBreakNow()
        case "skip-break": engine.skipBreak()
        case "pause": engine.pause(for: minutes.map { $0 * 60 })
        case "resume": engine.resume()
        case "toggle-pause": engine.isPaused ? engine.resume() : engine.pause(for: minutes.map { $0 * 60 })
        case "restart": engine.restartFocus()
        case "settings": openSettings()
        default: NSLog("Respite: unknown URL command \(command)")
        }
    }

    // MARK: Actions used by the views

    func startBreakNow() { engine.startBreakNow() }
    func snooze(minutes: Int) { engine.postpone(by: TimeInterval(minutes * 60)) }
    func skipBreak() { engine.skipBreak() }
    func pause(for duration: TimeInterval?) { engine.pause(for: duration) }
    func resume() { engine.resume() }
    func restartSession() { engine.restartFocus() }
    func previewBreak() { engine.startPreviewBreak() }
    func previewWellness(_ kind: WellnessKind) { wellness.show(kind) }
    func previewHeadsUp() { headsUp.show() }
    func lockScreen() { ScreenLocker.lock() }
    func quit() { NSApp.terminate(nil) }
    func closeQuickLook() { quickLook.close() }

    func openSettings() {
        quickLook.close()
        if settings == nil { settings = SettingsWindowController(coordinator: self) }
        settings?.show()
    }

    func showOnboarding() {
        quickLook.close()
        settings?.window.close()
        if onboarding == nil {
            let controller = OnboardingWindowController(coordinator: self)
            controller.onFinish = { [weak self] in self?.finishOnboarding() }
            onboarding = controller
        }
        onboarding?.show()
    }

    private func finishOnboarding() {
        prefs.hasCompletedOnboarding = true
        onboarding = nil
        engine.restartFocus()
        if engine.isPaused { engine.resume() }
        sounds.play(.ready)
        statusItem?.celebrate()
    }

    // MARK: Engine events

    private func handle(_ event: EngineEvent) {
        switch event {
        case .headsUp:
            headsUp.show()
        case .countdown:
            headsUp.hide()
            countdown.show()
        case .postponed, .paused, .resumed, .naturalBreak:
            headsUp.hide()
            countdown.hide()
        case .breakStarted(let session):
            headsUp.hide(immediately: true)
            countdown.hide(immediately: true)
            quickLook.close()
            wellness.dismiss()
            breaks.present(session)
        case .breakEnded(let session, let completed):
            breaks.dismiss(completed: completed)
            if session.kind == .preview, let window = onboarding?.window ?? settings?.window, window.isVisible {
                Task {
                    try? await Task.sleep(for: .milliseconds(700))
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                }
            }
        case .wellness(let kind):
            wellness.show(kind)
        }
    }
}
