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
                                                                   coordinator: coordinator))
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
            header
            TimelineView(.periodic(from: .now, by: 1)) { context in
                hero(now: context.date)
            }
            .padding(.top, 6)
            controls.padding(.top, 12)
            if prefs.longBreaksEnabled {
                cycle.padding(.top, 12)
            }
            rows.padding(.top, 10)
            footer.padding(.top, 10)
        }
        .padding(14)
        .frame(width: 300)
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
                    .font(.system(size: 12, weight: .semibold))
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
                    .font(.system(size: 14, weight: .semibold))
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
        VStack(spacing: 4) {
            Image(systemName: info.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.pulse, isActive: engine.isPaused || engine.isAway)
                .frame(height: 22)
            Text(info.label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(info.time)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(.snappy(duration: 0.35), value: info.time)
            Capsule()
                .fill(.primary.opacity(0.12))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: max(4, geo.size.width * info.progress))
                            .animation(.easeInOut(duration: 0.5), value: info.progress)
                    }
                }
                .frame(width: 180)
                .padding(.top, 6)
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
                        .font(.system(size: 12, weight: .medium))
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
    }

    // MARK: Cycle

    private var cycle: some View {
        let total = max(1, prefs.longBreakEvery)
        let done = min(engine.shortBreaksSinceLong, total - 1)
        return HStack(spacing: 10) {
            Text("Session \(done + 1) of \(total)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<total, id: \.self) { index in
                    ZStack {
                        if index < done {
                            Circle().fill(Theme.accent)
                        } else if index == done {
                            Circle().fill(.primary.opacity(0.12))
                            ProgressRing(progress: engine.isOnBreak ? 1 : engine.focusProgress, lineWidth: 2)
                        } else {
                            Circle().fill(.primary.opacity(0.12))
                        }
                    }
                    .frame(width: index == total - 1 ? 13 : 10, height: index == total - 1 ? 13 : 10)
                    .help(index == total - 1 ? "A long break follows this session" : "")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.primary.opacity(0.06)))
    }

    // MARK: Rows

    /// Four small stats in a 2×2 grid inside one panel — compact, so the popover stays small.
    private var rows: some View {
        let kind = engine.nextBreakKind
        let snoozes = prefs.skipDifficulty == .hardcore ? "Off" : engine.snoozesRemaining.map(String.init) ?? "∞"
        return Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                StatCell(symbol: "bolt.fill", value: TimeFormat.compact(engine.focusElapsed), label: "This session")
                StatCell(symbol: "leaf.fill", value: "\(kind.title) · \(TimeFormat.compact(engine.duration(for: kind)))", label: "Next break")
            }
            Divider().overlay(.primary.opacity(0.04)).gridCellColumns(2)
            GridRow {
                StatCell(symbol: "chart.bar.fill", value: TimeFormat.compact(engine.today.focusSeconds),
                         label: "Today · \(engine.today.breaksTaken) \(engine.today.breaksTaken == 1 ? "break" : "breaks")")
                StatCell(symbol: "zzz", value: snoozes, label: "Snoozes left")
            }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.primary.opacity(0.06)))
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
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}

struct StatCell: View {
    let symbol: String
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
