import SwiftUI

struct BreakView: View {
    let model: BreakModel
    let engine: FocusEngine
    let prefs: Preferences
    let displayID: CGDirectDisplayID
    let coordinator: AppCoordinator

    private var session: BreakSession? { engine.currentBreak ?? model.session }
    private var remaining: TimeInterval { session?.remaining ?? 0 }
    private var isRestful: Bool { (session?.duration ?? 0) >= 60 }

    var body: some View {
        ZStack {
            BreakBackdrop(model: model, background: model.background, displayID: displayID)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                clock
                    .padding(.top, 30)
                    .reveal(model.shown(.chrome), blur: 6, y: -12)

                Spacer()

                if isRestful {
                    BreathingGuide()
                        .frame(width: 170, height: 170)
                        .padding(.bottom, 34)
                        .reveal(model.shown(.body), blur: 24, scale: 0.7)
                }

                Text(model.title)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .reveal(model.shown(.title), blur: 18, scale: 0.985)

                Text(model.subtitle)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640)
                    .padding(.top, 14)
                    .reveal(model.shown(.body), blur: 12)

                Capsule()
                    .fill(.primary.opacity(0.35))
                    .frame(width: 64, height: 2)
                    .padding(.top, 32)
                    .reveal(model.shown(.body), blur: 4, scale: 0.4)

                Text(TimeFormat.clock(remaining))
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy(duration: 0.4), value: Int(remaining.rounded(.up)))
                    .padding(.top, 28)
                    .reveal(model.shown(.body), blur: 12)

                Spacer()

                controls
                    .reveal(model.shown(.chrome), blur: 6, y: 26)
                hint
                    .padding(.top, 14)
                    .padding(.bottom, 44)
                    .reveal(model.shown(.chrome), blur: 4, y: 18)
            }
            .padding(.horizontal, 40)
            .foregroundStyle(.primary)
            .shadow(color: Theme.textShadow, radius: 14, y: 2)
        }
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            Label(context.date.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.9))
        }
    }

    private var skipState: SkipState {
        guard let session else { return .hidden }
        return engine.skipState(for: session)
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 12) {
            switch skipState {
            case .hidden:
                EmptyView()
            case .locked(let progress):
                Button {} label: {
                    HStack(spacing: 8) {
                        ProgressRing(progress: progress, lineWidth: 2)
                            .frame(width: 13, height: 13)
                            .animation(.linear(duration: 0.5), value: progress)
                        Text("Skip break")
                    }
                }
                .buttonStyle(GlassButtonStyle(size: .large))
                .disabled(true)
            case .skip:
                Button { coordinator.skipBreak() } label: { Label("Skip break", systemImage: "chevron.forward.2") }
                    .buttonStyle(GlassButtonStyle(size: .large))
            case .end:
                Button { coordinator.skipBreak() } label: { Label("End break", systemImage: "checkmark") }
                    .buttonStyle(GlassButtonStyle(prominent: true, size: .large))
            }
            if ScreenLocker.isAvailable, session?.kind != .preview {
                Button { coordinator.lockScreen() } label: { Label("Lock screen", systemImage: "lock.fill") }
                    .buttonStyle(GlassButtonStyle(size: .large))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: skipState)
        .frame(height: 44)
    }

    @ViewBuilder
    private var hint: some View {
        Group {
            switch skipState {
            case .hidden:
                Text("Hardcore mode: this break can't be skipped.")
            case .locked:
                Text("Skipping unlocks in a moment.")
            case .skip, .end:
                HStack(spacing: 5) {
                    Text("Press")
                    KeyCap(text: "esc")
                    Text("twice to skip")
                }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.primary.opacity(0.6))
    }
}

/// What's behind the text: the user's own desktop melting into a blur, or the aurora.
struct BreakBackdrop: View {
    let model: BreakModel
    let background: BreakBackground
    let displayID: CGDirectDisplayID

    var body: some View {
        let on = model.shown(.backdrop)
        ZStack {
            switch background {
            case .desktop:
                if let image = model.snapshots[displayID] {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: on ? 48 : 0, opaque: true)
                        .saturation(on ? 1.3 : 1)
                } else {
                    // The snapshot failed (e.g. a display was just plugged in): use the aurora instead.
                    AmbientBackground(scene: .aurora, warmth: 0.35)
                        .opacity(on ? 1 : 0)
                }
                Theme.scrim.opacity(on ? 1 : 0)
                AuroraBackground(warmth: 0.3, speed: 0.8)
                    .blendMode(.softLight)
                    .opacity(on ? 0.55 : 0)
            case .aurora, .silk, .water, .drift:
                AmbientBackground(scene: background.scene ?? .aurora, warmth: 0.35)
                    .opacity(on ? 1 : 0)
                    .scaleEffect(on ? 1 : 1.06)
            }
        }
    }
}

/// Slow breathing circle for longer breaks: 4 s in, 6 s out.
struct BreathingGuide: View {
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 10)
            let inhale = t < 4
            let p = inhale ? ease(t / 4) : 1 - ease((t - 4) / 6)
            // Fade the label around each switch.
            let edge = inhale ? min(t, 4 - t) : min(t - 4, 10 - t)
            let labelOpacity = min(1, edge / 0.45)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.accent.opacity(0.45), Color.primary.opacity(0.06), .clear],
                                         center: .center, startRadius: 4, endRadius: 85))
                    .scaleEffect(0.55 + 0.45 * p)
                Circle()
                    .strokeBorder(.primary.opacity(0.35), lineWidth: 1.2)
                    .scaleEffect(0.55 + 0.45 * p)
                Circle()
                    .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
                Text(inhale ? "Breathe in" : "Breathe out")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .opacity(labelOpacity)
            }
        }
    }

    private func ease(_ x: Double) -> Double {
        let x = max(0, min(1, x))
        return x * x * (3 - 2 * x)
    }
}
