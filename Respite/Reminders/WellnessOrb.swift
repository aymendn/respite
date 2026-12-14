import AppKit
import SwiftUI
import Observation

enum OrbStage: Int, Comparable {
    case hidden, popped, playing, leaving
    static func < (a: OrbStage, b: OrbStage) -> Bool { a.rawValue < b.rawValue }
}

@Observable
final class OrbModel {
    var stage: OrbStage = .hidden
    var kind: WellnessKind = .posture
    var size: CGFloat = 78
}

/// Shows the posture/blink orb: pops in with a ripple, plays its little animation, then folds away.
/// It ignores the mouse, so it never gets in the way.
final class WellnessOrbController {
    private unowned let coordinator: AppCoordinator
    private var panel: FloatingPanel?
    private let model = OrbModel()
    private var generation = 0

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func show(_ kind: WellnessKind) {
        generation += 1
        let gen = generation
        panel?.orderOut(nil)

        let prefs = coordinator.prefs
        model.kind = kind
        model.size = prefs.reminderSize.diameter
        model.stage = .hidden

        let side = model.size * 2.6
        let size = NSSize(width: max(side, 240), height: side + 40)
        let panel = FloatingPanel(size: size, level: .statusBar, clickThrough: true)
        panel.contentView = NSHostingView(rootView: WellnessOrbView(model: model))
        if let screen = NSScreen.withMouse {
            panel.setFrameOrigin(Self.origin(for: prefs.reminderPosition, size: size, in: screen.visibleFrame))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        coordinator.sounds.play(kind == .posture ? .posture : .blink)
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            guard gen == generation else { return }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) { model.stage = .popped }
            try? await Task.sleep(for: .milliseconds(450))
            guard gen == generation else { return }
            withAnimation(.easeOut(duration: 0.3)) { model.stage = .playing }
            try? await Task.sleep(for: .seconds(4))
            guard gen == generation else { return }
            dismiss()
        }
    }

    func dismiss() {
        guard let panel else { return }
        generation += 1
        let gen = generation
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { model.stage = .leaving }
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard gen == generation else { return }
            panel.orderOut(nil)
            self.panel = nil
            model.stage = .hidden
        }
    }

    static func origin(for position: Int, size: NSSize, in frame: NSRect) -> NSPoint {
        let col = CGFloat(position % 3), row = CGFloat(position / 3)
        let x = frame.minX + (frame.width - size.width) * col / 2
        let y = frame.maxY - size.height - (frame.height - size.height) * row / 2
        return NSPoint(x: x, y: y)
    }
}

struct WellnessOrbView: View {
    let model: OrbModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let stage = model.stage
        let visible = stage >= .popped && stage != .leaving
        VStack(spacing: 12) {
            ZStack {
                RippleRings(color: Theme.accent, active: stage >= .popped)
                WellnessGlyph(kind: model.kind, size: model.size, trigger: stage == .playing)
            }
            .frame(width: model.size * 2.2, height: model.size * 2.2)
            .scaleEffect(visible ? 1 : (stage == .leaving ? 0.4 : 0.2))
            .blur(radius: visible ? 0 : 10)
            .opacity(visible ? 1 : 0)

            Text(model.kind == .posture ? "Sit tall, shoulders soft" : "Blink slowly a few times")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Preferences.shared.appColor.onColor(dark: colorScheme == .dark))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent))
                .shadow(color: Theme.accent.opacity(0.35), radius: 8, y: 2)
                .reveal(stage == .playing, blur: 6, y: -6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Two soft rings that spread out once when the orb arrives.
struct RippleRings: View {
    let color: Color
    let active: Bool

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .stroke(color.opacity(0.8), lineWidth: 2)
                    .scaleEffect(active ? 1.0 : 0.45)
                    .opacity(active ? 0 : 0.9)
                    .animation(.easeOut(duration: 1.3).delay(Double(i) * 0.28), value: active)
            }
        }
    }
}


/// A looping preview for onboarding/settings cards.
struct WellnessGlyphPreview: View {
    let kind: WellnessKind
    var size: CGFloat = 64
    @State private var trigger = false

    var body: some View {
        WellnessGlyph(kind: kind, size: size, trigger: trigger)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    trigger.toggle()
                }
            }
    }
}
