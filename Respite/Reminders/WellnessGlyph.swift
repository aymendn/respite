import SwiftUI

/// The reminder orb. Nature and geometry only:
/// - Posture: an arrow that lifts and settles, like straightening up.
/// - Blink: an exclamation mark that gives two quick pulses, like a gentle tap on the shoulder.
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
            // A clean disc in the app colour: slightly lighter at the top, soft glow of the same colour.
            Circle()
                .fill(LinearGradient(colors: [Preferences.shared.appColor.tone(dark: colorScheme == .dark, toward: .white, by: 0.18), Theme.accent],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: Theme.accent.opacity(0.45), radius: size * 0.22)

            switch kind {
            case .posture: posture
            case .blink: nudge
            }
        }
        .frame(width: size, height: size)
    }

    private var posture: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: size * 0.42, weight: .heavy))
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

    /// Two quick pulses: grow, settle, grow, settle.
    private var nudge: some View {
        Image(systemName: "exclamationmark")
            .font(.system(size: size * 0.42, weight: .heavy))
            .foregroundStyle(glyphColor)
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { content, scale in
                content.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1.28, duration: 0.16)
                    SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
                    LinearKeyframe(1.0, duration: 0.15)
                    CubicKeyframe(1.28, duration: 0.16)
                    SpringKeyframe(1.0, duration: 0.45, spring: .bouncy)
                }
            }
    }
}
