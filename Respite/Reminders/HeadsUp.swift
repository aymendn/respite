import AppKit
import SwiftUI
import Observation

@Observable
final class RevealModel {
    var visible = false
}

/// Card at the top of the screen about a minute before a break, with start-now and snooze buttons.
final class HeadsUpController {
    private unowned let coordinator: AppCoordinator
    private var panel: FloatingPanel?
    private let model = RevealModel()
    private var generation = 0

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func show() {
        generation += 1
        let gen = generation
        if panel == nil {
            let size = NSSize(width: 480, height: 150)
            let panel = FloatingPanel(size: size, level: .statusBar, clickThrough: false)
            panel.contentView = NSHostingView(rootView: HeadsUpView(model: model, engine: coordinator.engine,
                                                                    coordinator: coordinator,
                                                                    message: Self.messages.randomElement()!,
                                                                    close: { [weak self] in self?.hide() }).respiteType())
            if let screen = NSScreen.withMouse {
                let frame = screen.visibleFrame
                panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height))
            }
            panel.orderFrontRegardless()
            self.panel = panel
        }
        coordinator.sounds.play(.headsUp)
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { model.visible = true }
            try? await Task.sleep(for: .seconds(max(3, coordinator.prefs.headsUpVisibleSeconds)))
            guard gen == generation else { return }
            hide()
        }
    }

    func hide(immediately: Bool = false) {
        guard let panel else { return }
        generation += 1
        let gen = generation
        if immediately {
            model.visible = false
            panel.orderOut(nil)
            self.panel = nil
            return
        }
        withAnimation(.easeIn(duration: 0.25)) { model.visible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard gen == generation else { return }
            panel.orderOut(nil)
            self.panel = nil
        }
    }

    static let messages = [
        "Find a good stopping point — a break is on its way.",
        "Finish this thought, then let your eyes rest.",
        "A breather is close. Save your work and wind down.",
        "Wrap up the sentence you're on. Rest is coming.",
    ]
}

struct HeadsUpView: View {
    let model: RevealModel
    let engine: FocusEngine
    let coordinator: AppCoordinator
    let message: String
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RespiteMark(size: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    Text("\(engine.nextBreakKind.title) break in ")
                    Text(TimeFormat.menuBar(engine.focusRemaining))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: Int(engine.focusRemaining.rounded(.up)))
                }
                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                Text(message)
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Button("Start now") { coordinator.startBreakNow() }
                        .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
                    if engine.canSnooze {
                        ForEach([1, 5, 15], id: \.self) { minutes in
                            Button("+\(minutes)m") { coordinator.snooze(minutes: minutes) }
                                .buttonStyle(GlassButtonStyle(size: .small))
                        }
                    }
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(.primary.opacity(0.1)))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 410)
        .background(PanelBackground(radius: 16))
        .shadow(color: .black.opacity(0.16), radius: 22, y: 8)
        .foregroundStyle(.primary)
        .reveal(model.visible, blur: 4, y: -20, scale: 0.98)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 8)
    }
}

// MARK: - Cursor countdown

/// The last few seconds before a break: a small pill that follows the mouse.
final class CursorCountdownController {
    private unowned let coordinator: AppCoordinator
    private var panel: FloatingPanel?
    private var timer: Timer?
    private let model = RevealModel()
    private var position = NSPoint.zero
    private var generation = 0
    private let size = NSSize(width: 230, height: 70)

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func show() {
        generation += 1
        if panel != nil { return }
        let panel = FloatingPanel(size: size, level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1), clickThrough: true)
        panel.contentView = NSHostingView(rootView: CountdownPill(model: model, engine: coordinator.engine).respiteType())
        position = target()
        panel.setFrameOrigin(position)
        panel.orderFrontRegardless()
        self.panel = panel

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        Task {
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { model.visible = true }
        }
    }

    func hide(immediately: Bool = false) {
        guard let panel else { return }
        generation += 1
        let gen = generation
        let finish = { [weak self] in
            guard let self else { return }
            self.timer?.invalidate()
            self.timer = nil
            panel.orderOut(nil)
            self.panel = nil
        }
        if immediately {
            model.visible = false
            finish()
            return
        }
        withAnimation(.easeIn(duration: 0.2)) { model.visible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(240))
            guard gen == generation else { return }
            finish()
        }
    }

    /// Bottom-right of the cursor, kept on screen.
    private func target() -> NSPoint {
        let mouse = NSEvent.mouseLocation
        var p = NSPoint(x: mouse.x + 6, y: mouse.y - size.height - 6)
        if let frame = NSScreen.withMouse?.visibleFrame {
            p.x = min(max(p.x, frame.minX), frame.maxX - size.width)
            p.y = min(max(p.y, frame.minY), frame.maxY - size.height)
        }
        return p
    }

    private func follow() {
        guard let panel else { return }
        let t = target()
        // Ease toward the cursor so the pill trails it softly.
        position.x += (t.x - position.x) * 0.28
        position.y += (t.y - position.y) * 0.28
        panel.setFrameOrigin(position)
    }
}

struct CountdownPill: View {
    let model: RevealModel
    let engine: FocusEngine

    var body: some View {
        let seconds = Int(engine.focusRemaining.rounded(.up))
        HStack(spacing: 10) {
            RespiteMark(size: 26)
            HStack(spacing: 0) {
                Text("\(engine.nextBreakKind.title) break in ")
                Text(verbatim: String(seconds))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy, value: seconds)
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .background(PanelBackground(radius: 18))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
        .foregroundStyle(.primary)
        .reveal(model.visible, blur: 4, scale: 0.85)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
    }
}
