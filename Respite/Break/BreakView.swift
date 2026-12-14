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

    /// Over the sky, text is white with a soft shadow; over the blurred desktop it follows the appearance.
    private var overScene: Bool { model.background == .sky }

    var body: some View {
        ZStack {
            BreakBackdrop(model: model, background: model.background, displayID: displayID)
                .ignoresSafeArea()

            GeometryReader { geo in
            VStack(spacing: 0) {
                clock
                    .padding(.top, 30)
                    .reveal(model.shown(.chrome), blur: 4, y: -10)

                // The words sit in the open sky, above the horizon.
                Spacer().frame(height: max(16, geo.size.height * (isRestful ? 0.08 : 0.16)))

                if isRestful {
                    BreathingGuide()
                        .frame(width: 150, height: 150)
                        .padding(.bottom, 36)
                        .reveal(model.shown(.body), blur: 12, scale: 0.8)
                }

                Text(model.title)
                    .font(.title(58))
                    .tracking(-1.2)
                    .multilineTextAlignment(.center)
                    .reveal(model.shown(.title), blur: 10, y: 8, scale: 1)

                Text(model.subtitle)
                    .font(.system(size: 19, weight: .medium, design: .rounded))
                    .foregroundStyle(overScene ? AnyShapeStyle(Theme.skySub) : AnyShapeStyle(.primary.opacity(0.85)))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 600)
                    .padding(.top, 12)
                    .reveal(model.shown(.body), blur: 6, y: 6, scale: 1)

                Text(TimeFormat.clock(remaining))
                    .font(.system(size: 44, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy(duration: 0.4), value: Int(remaining.rounded(.up)))
                    .padding(.top, 30)
                    .reveal(model.shown(.body), blur: 6, y: 6, scale: 1)

                Spacer()

                controls
                    .reveal(model.shown(.chrome), blur: 4, y: 20)
                hint
                    .padding(.top, 14)
                    .padding(.bottom, 44)
                    .reveal(model.shown(.chrome), blur: 4, y: 14)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            }
            .padding(.horizontal, 40)
            .foregroundStyle(overScene ? AnyShapeStyle(Theme.skyInk) : AnyShapeStyle(.primary))
            .shadow(color: overScene ? Theme.skyShadow : Theme.textShadow, radius: 18, y: 1)
        }
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .opacity(0.8)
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
                .buttonStyle(BreakButtonStyle(onScene: overScene))
                .disabled(true)
            case .skip:
                Button { coordinator.skipBreak() } label: { Label("Skip break", systemImage: "chevron.forward.2") }
                    .buttonStyle(BreakButtonStyle(onScene: overScene))
            case .end:
                Button { coordinator.skipBreak() } label: { Label("End break", systemImage: "checkmark") }
                    .buttonStyle(BreakButtonStyle(onScene: overScene, prominent: true))
            }
            if ScreenLocker.isAvailable, session?.kind != .preview {
                Button { coordinator.lockScreen() } label: { Label("Lock screen", systemImage: "lock.fill") }
                    .buttonStyle(BreakButtonStyle(onScene: overScene))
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
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .opacity(overScene ? 0.85 : 0.62)
        .padding(.horizontal, overScene ? 12 : 0)
        .padding(.vertical, overScene ? 6 : 0)
        .background(Capsule().fill(overScene ? Theme.skyMist : .clear))
    }
}

/// What's behind the text: the sky, or the user's own desktop melting into a blur.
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
                        .saturation(on ? 1.2 : 1)
                } else {
                    // The snapshot failed (e.g. a display was just plugged in): show the sky instead.
                    SkyBackground().opacity(on ? 1 : 0)
                }
                Theme.scrim.opacity(on ? 1 : 0)
            case .sky:
                SkyBackground()
                    .opacity(on ? 1 : 0)
                    .scaleEffect(on ? 1 : 1.04)
                // A faint mist behind the words; they sit in open sky, above the clouds.
                RadialGradient(colors: [Theme.skyMist, Theme.skyMist.opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 520)
                    .scaleEffect(x: 1.6, y: 1)
                    .opacity(on ? 0.45 : 0)
            }
        }
    }
}

/// Slow breathing circle for longer breaks: 4 s in, 6 s out. One soft disc, nothing that glows.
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
                    .fill(Theme.skyMist.opacity(0.7 + 0.3 * p))
                    .overlay(Circle().strokeBorder(.primary.opacity(0.16), lineWidth: 1))
                    .scaleEffect(0.62 + 0.38 * p)
                Text(inhale ? "Breathe in" : "Breathe out")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .opacity(labelOpacity * 0.9)
            }
        }
    }

    private func ease(_ x: Double) -> Double {
        let x = max(0, min(1, x))
        return x * x * (3 - 2 * x)
    }
}

/// Quiet buttons for the break screen: a faint fill that brightens on hover.
struct BreakButtonStyle: ButtonStyle {
    var onScene: Bool
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        BreakButtonBody(configuration: configuration, onScene: onScene, prominent: prominent)
    }

    private struct BreakButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let onScene: Bool
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let ink: Color = onScene ? Theme.skyInk : .primary
            configuration.label
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .foregroundStyle(ink.opacity(isEnabled ? (hovering || prominent ? 1 : 0.82) : 0.45))
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(onScene ? AnyShapeStyle(Theme.skyMist.opacity(prominent || hovering ? 1 : 0.85))
                                  : AnyShapeStyle(ink.opacity(prominent ? 0.24 : hovering ? 0.18 : 0.1))))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(ink.opacity(0.18), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.15), value: hovering)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}
