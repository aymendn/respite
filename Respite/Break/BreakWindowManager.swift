import AppKit
import SwiftUI
import Observation

enum BreakStage: Int, Comparable {
    case hidden, backdrop, title, body, chrome, leaving
    static func < (a: BreakStage, b: BreakStage) -> Bool { a.rawValue < b.rawValue }
}

/// State shared by the break view on every display.
@Observable
final class BreakModel {
    var session: BreakSession?
    var stage: BreakStage = .hidden
    var title = ""
    var subtitle = ""
    var snapshots: [CGDirectDisplayID: CGImage] = [:]
    /// The background this break uses (fixed when it starts).
    var background: BreakBackground = .sky

    func shown(_ s: BreakStage) -> Bool { stage >= s && stage != .leaving }
}

final class BreakWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Puts one break window on every display, runs the staged entrance and exit, and handles keys.
final class BreakWindowManager {
    let model = BreakModel()
    private unowned let coordinator: AppCoordinator
    private var windows: [CGDirectDisplayID: BreakWindow] = [:]
    private var keyMonitor: Any?
    private var lastEscape: Date?
    private var previousApp: NSRunningApplication?
    private var activity: NSObjectProtocol?
    private var generation = 0

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: Present

    func present(_ session: BreakSession) {
        generation += 1
        let gen = generation
        if !windows.isEmpty { tearDown() }

        let copy = BreakCopy.pick(for: session, mode: coordinator.prefs.mode)
        model.session = session
        model.title = copy.title
        model.subtitle = copy.subtitle
        model.stage = .hidden
        model.snapshots = [:]
        model.background = coordinator.prefs.effectiveBreakBackground

        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        coordinator.sounds.play(.breakStart)

        Task {
            if model.background == .desktop {
                let shots = await DesktopSnapshotter.capture()
                guard gen == generation else { return }
                model.snapshots = shots
            }
            guard gen == generation else { return }
            buildWindows()
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                             reason: "Break in progress")
            installKeyMonitor()
            await runEntrance(gen)
        }
    }

    /// Entrance: desktop blurs (~1.1 s) → title de-blurs → subtitle, divider, timer → clock and buttons.
    private func runEntrance(_ gen: Int) async {
        // One frame at `.hidden` so the first state renders before animating.
        try? await Task.sleep(for: .milliseconds(30))
        guard gen == generation else { return }
        let slow = !reduceMotion
        withAnimation(.easeInOut(duration: slow ? 1.1 : 0.35)) { model.stage = .backdrop }
        try? await Task.sleep(for: .milliseconds(slow ? 850 : 200))
        guard gen == generation else { return }
        withAnimation(.spring(response: 0.7, dampingFraction: 0.9)) { model.stage = .title }
        try? await Task.sleep(for: .milliseconds(slow ? 320 : 80))
        guard gen == generation else { return }
        withAnimation(.spring(response: 0.7, dampingFraction: 0.9)) { model.stage = .body }
        try? await Task.sleep(for: .milliseconds(slow ? 380 : 80))
        guard gen == generation else { return }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.86)) { model.stage = .chrome }
    }

    // MARK: Dismiss

    func dismiss(completed: Bool) {
        guard !windows.isEmpty else {
            // The break ended before the windows came up (e.g. snapshot still running).
            generation += 1
            return
        }
        generation += 1
        let gen = generation
        if completed { coordinator.sounds.play(.breakEnd) }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.25 : 0.6)) { model.stage = .leaving }
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 280 : 650))
            guard gen == generation else { return }
            tearDown()
            previousApp?.activate()
            previousApp = nil
        }
    }

    private func tearDown() {
        for window in windows.values {
            window.orderOut(nil)
            window.contentView = nil
        }
        windows.removeAll()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        model.stage = .hidden
        model.snapshots = [:]
    }

    // MARK: Windows

    private func buildWindows() {
        for screen in NSScreen.screens {
            addWindow(for: screen)
        }
        NSApp.activate()
        let keyScreen = NSScreen.withMouse?.displayID
        (windows[keyScreen ?? 0] ?? windows.values.first)?.makeKeyAndOrderFront(nil)
    }

    private func addWindow(for screen: NSScreen) {
        let id = screen.displayID
        let window = BreakWindow(screen: screen)
        window.contentView = NSHostingView(rootView: BreakView(model: model, engine: coordinator.engine,
                                                               prefs: coordinator.prefs, displayID: id,
                                                               coordinator: coordinator).respiteType())
        window.orderFrontRegardless()
        windows[id] = window
    }

    /// Displays were plugged, unplugged or rearranged mid-break.
    func reconcileScreens() {
        guard !windows.isEmpty else { return }
        let current = Dictionary(uniqueKeysWithValues: NSScreen.screens.map { ($0.displayID, $0) })
        for (id, window) in windows where current[id] == nil {
            window.orderOut(nil)
            windows[id] = nil
        }
        for (id, screen) in current {
            if let window = windows[id] {
                window.setFrame(screen.frame, display: true)
            } else {
                addWindow(for: screen)
            }
        }
    }

    // MARK: Keys

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            let isEscape = event.keyCode == 53
            MainActor.assumeIsolated {
                if isEscape { self?.handleEscape() }
            }
            return nil // swallow keys while the break is up
        }
    }

    private func handleEscape() {
        let now = Date()
        if let last = lastEscape, now.timeIntervalSince(last) < 1.2 {
            lastEscape = nil
            coordinator.skipBreak()
        } else {
            lastEscape = now
        }
    }
}

/// Original break copy. Short eye breaks, longer rests and long stretch breaks each have their own pool.
enum BreakCopy {
    struct Line { let title: String; let subtitle: String }

    static let eyes: [Line] = [
        Line(title: "Look far away", subtitle: "Find the farthest thing you can see and let your eyes rest on it."),
        Line(title: "Soften your gaze", subtitle: "Let your focus drift past the screen until the timer runs out."),
        Line(title: "Rest your eyes", subtitle: "Look out a window or across the room. Blink slowly."),
        Line(title: "Find the horizon line", subtitle: "Anything twenty feet away will do. Let it fill your view."),
    ]

    static let rest: [Line] = [
        Line(title: "Session complete", subtitle: "Nice work. Step back, breathe, and let your mind wander."),
        Line(title: "Time to recharge", subtitle: "Stand up, roll your shoulders, refill your water."),
        Line(title: "Pause and breathe", subtitle: "Follow the circle. In through the nose, slowly out."),
    ]

    static let long: [Line] = [
        Line(title: "Take a proper break", subtitle: "Walk around, stretch your back, look outside for a while."),
        Line(title: "Move a little", subtitle: "You've earned a longer rest. Get up and change your view."),
        Line(title: "Step away for a bit", subtitle: "Make a drink, stretch, come back with fresh eyes."),
    ]

    static func pick(for session: BreakSession, mode: FocusMode) -> Line {
        switch session.kind {
        case .preview:
            return Line(title: "This is a break", subtitle: "It ends on its own in a few seconds. Press esc twice to leave early.")
        case .long:
            return long.randomElement()!
        case .short, .custom:
            return session.duration >= 60 ? rest.randomElement()! : eyes.randomElement()!
        }
    }
}
