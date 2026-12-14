import AppKit
import SwiftUI

/// The small control panel under the menu bar item: a system popover, so opening and closing use
/// macOS's own animation and the system handles outside clicks and Esc (an idea from TomatoBar).
final class QuickLookPanelController: NSObject, NSPopoverDelegate {
    private unowned let coordinator: AppCoordinator
    private let popover = NSPopover()

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    var isOpen: Bool { popover.isShown }

    func toggle(below button: NSStatusBarButton) {
        if isOpen { close() } else { open(below: button) }
    }

    func open(below button: NSStatusBarButton) {
        // A fresh view each time, so it always opens in its current state.
        let hosting = NSHostingController(rootView: QuickLookView(engine: coordinator.engine, prefs: coordinator.prefs,
                                                                   coordinator: coordinator).respiteType())
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        // Popovers otherwise take the menu bar's look (which follows the wallpaper); use the app's theme.
        popover.appearance = NSApp.effectiveAppearance
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func close() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        // Drop the view so its timeline stops while closed.
        popover.contentViewController = nil
    }
}

struct QuickLookView: View {
    let engine: FocusEngine
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator

    var body: some View {
        VStack(spacing: 0) {
            header.cascade(0, y: 3, quick: true)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                hero(now: context.date)
            }
            .padding(.top, 14)
            .cascade(1, quick: true)
            controls.padding(.top, 16).cascade(2, quick: true)
            summary.padding(.top, 16).cascade(3, quick: true)
            Divider().padding(.top, 14).padding(.horizontal, 2).cascade(4, y: 0, quick: true)
            footer.padding(.top, 10).cascade(4, y: 4, quick: true)
        }
        .padding(16)
        // Room at the bottom for a band of clouds, below the footer.
        .padding(.bottom, 46)
        .frame(width: 300)
        .background(alignment: .bottom) {
            CloudStrip(time: 6, zoom: 0.42).frame(height: 64)
        }
        // A solid page behind it all, so the panel reads the same over any wallpaper or window.
        .background(Theme.paper.padding(-20))
        .tint(Theme.accent)
        .foregroundStyle(.primary)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Menu {
                ForEach(FocusMode.allCases.filter { $0 != .custom }) { mode in
                    Button {
                        prefs.apply(mode)
                    } label: {
                        Label("\(mode.title) — \(Preferences.summary(mode.preset!))", systemImage: mode.symbol)
                    }
                }
                Divider()
                Button("Customize…") { coordinator.openSettings() }
            } label: {
                Label(prefs.mode.title, systemImage: prefs.mode.symbol)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            .tint(.primary) // neutral: the app colour is kept for progress and primary actions

            Spacer()

            Button {
                coordinator.openSettings()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
    }

    // MARK: Hero

    @ViewBuilder
    private func hero(now: Date) -> some View {
        let info = heroInfo(now: now)
        VStack(spacing: 2) {
            Text(info.label)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.5), value: info.label)
            Text(info.time)
                .font(.system(size: 46, weight: .light, design: .rounded))
                .tracking(-0.5)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy(duration: 0.35), value: info.time)
            Capsule()
                .fill(.primary.opacity(0.08))
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(3, geo.size.width * info.progress))
                            .animation(.easeInOut(duration: 0.5), value: info.progress)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
        }
    }

    private func heroInfo(now: Date) -> (symbol: String, label: String, time: String, progress: Double) {
        switch engine.phase {
        case .focusing:
            if engine.isAway {
                return ("moon.zzz.fill", "Away — the timer is waiting", TimeFormat.clock(engine.focusRemaining), engine.focusProgress)
            }
            return ("hourglass", "\(engine.nextBreakKind.title) break in", TimeFormat.clock(engine.focusRemaining), engine.focusProgress)
        case .onBreak(let s):
            return ("leaf.fill", "On a \(s.kind.title.lowercased()) break", TimeFormat.clock(s.remaining), s.progress)
        case .paused(let until):
            if let until {
                return ("pause.circle.fill", "Paused — resumes by itself", TimeFormat.clock(until.timeIntervalSince(now)), engine.focusProgress)
            }
            if engine.isWaitingAfterBreak {
                return ("play.circle.fill", "Break's over. Ready when you are", TimeFormat.clock(engine.focusRemaining), 0)
            }
            return ("pause.circle.fill", "Paused", TimeFormat.clock(engine.focusRemaining), engine.focusProgress)
        }
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 8) {
            switch engine.phase {
            case .focusing:
                Button("Start break") { coordinator.startBreakNow() }
                    .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
                ForEach([1, 5, 15], id: \.self) { minutes in
                    Button("+\(minutes)m") { coordinator.snooze(minutes: minutes) }
                        .buttonStyle(GlassButtonStyle(size: .small))
                        .disabled(!engine.canSnooze)
                }
            case .onBreak(let s):
                switch engine.skipState(for: s) {
                case .end:
                    Button("End break") { coordinator.skipBreak() }
                        .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
                case .skip:
                    Button("Skip break") { coordinator.skipBreak() }
                        .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
                case .locked, .hidden:
                    Text("Enjoy the break")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            case .paused:
                Button {
                    coordinator.resume()
                } label: {
                    Label(engine.isWaitingAfterBreak ? "Start focus" : "Resume", systemImage: "play.fill")
                }
                .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
                Button("Start break") { coordinator.startBreakNow() }
                    .buttonStyle(GlassButtonStyle(size: .small))
            }
        }
        .frame(height: 30)
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: phaseKey)
    }

    private var phaseKey: Int {
        switch engine.phase {
        case .focusing: 0
        case .onBreak: 1
        case .paused: 2
        }
    }

    // MARK: Summary

    /// Two quiet lines instead of a dashboard: where you are in the cycle, and how today is going.
    private var summary: some View {
        let kind = engine.nextBreakKind
        let total = max(1, prefs.longBreakEvery)
        let done = min(engine.shortBreaksSinceLong, total - 1)
        let next = "\(kind.title) break · \(TimeFormat.compact(engine.duration(for: kind)))"
        let breaks = engine.today.breaksTaken
        var today = "\(TimeFormat.compact(engine.today.focusSeconds)) focused today · \(breaks) \(breaks == 1 ? "break" : "breaks")"
        if prefs.skipDifficulty != .hardcore, let left = engine.snoozesRemaining {
            today += " · \(left) \(left == 1 ? "snooze" : "snoozes") left"
        }
        return VStack(spacing: 3) {
            Text(prefs.longBreaksEnabled ? "Session \(done + 1) of \(total) · next, a \(next.lowercased())" : "Next, a \(next.lowercased())")
            Text(today)
        }
        .font(.system(size: 11.5, design: .rounded))
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            if engine.isPaused {
                Button { coordinator.resume() } label: { Label("Resume", systemImage: "play.fill") }
                    .buttonStyle(.plain)
            } else {
                Menu {
                    Button("For 15 minutes") { coordinator.pause(for: 15 * 60) }
                    Button("For 30 minutes") { coordinator.pause(for: 30 * 60) }
                    Button("For 1 hour") { coordinator.pause(for: 60 * 60) }
                    Button("Until I resume") { coordinator.pause(for: nil) }
                    Divider()
                    Button("Restart this session") { coordinator.restartSession() }
                } label: {
                    Label("Pause", systemImage: "pause.fill")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .tint(.secondary) // same as Quit
            }
            Spacer()
            Button { coordinator.quit() } label: { Label("Quit", systemImage: "power") }
                .buttonStyle(.plain)
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}
