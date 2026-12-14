import SwiftUI

/// The reminder orb. Nature and geometry only:
/// - Posture: an arrow that lifts and settles, like straightening up.
/// - Blink: an exclamation mark that gently pulses twice.
/// `trigger` replays the animation each time it changes.
struct WellnessGlyph: View {
    let kind: WellnessKind
    let size: CGFloat
    var trigger: Bool
    @Environment(\.colorScheme) private var colorScheme

    /// Symbol colour with good contrast on the app colour (dark on light colours, white on dark ones).
    private var glyphColor: Color { Preferences.shared.appColor.onColor(dark: colorScheme == .dark) }

    var body: some View {
        ZStack {
            // A clean disc in the app colour, slightly lighter at the top, resting on a soft shadow. No glow.
            Circle()
                .fill(LinearGradient(colors: [Preferences.shared.appColor.tone(dark: colorScheme == .dark, toward: .white, by: 0.12), Theme.accent],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.2), radius: size * 0.14, y: size * 0.05)

            switch kind {
            case .posture: posture
            case .blink: nudge
            }
        }
        .frame(width: size, height: size)
    }

    private var posture: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
            .foregroundStyle(glyphColor)
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { content, y in
                content.offset(y: y)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-size * 0.12, duration: 0.3)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                    CubicKeyframe(-size * 0.12, duration: 0.3)
                    SpringKeyframe(0, duration: 0.6, spring: .bouncy)
                }
            }
    }

    /// Two gentle pulses: the mark swells a little and settles, twice.
    private var nudge: some View {
        Image(systemName: "exclamationmark")
            .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
            .foregroundStyle(glyphColor)
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { content, scale in
                content.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1.15, duration: 0.25)
                    SpringKeyframe(1.0, duration: 0.5, spring: .bouncy)
                    CubicKeyframe(1.15, duration: 0.25)
                    SpringKeyframe(1.0, duration: 0.6, spring: .bouncy)
                }
            }
    }
}
