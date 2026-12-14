import SwiftUI

/// The Respite mark, same as the app icon: a progress ring with a centre dot on a deep aurora-blue tile.
/// Animated gently: the ring slowly fills and eases back, the dot breathes. Still under Reduce Motion.
struct RespiteMark: View {
    var size: CGFloat = 120
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // #346EA4 → #1A5092 from the aurora palette
    static let top = Color(red: 0x34 / 255, green: 0x6E / 255, blue: 0xA4 / 255)
    static let bottom = Color(red: 0x1A / 255, green: 0x50 / 255, blue: 0x92 / 255)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSince(start)
            // 0…1…0 over 8 s
            let wave = (1 - cos(t * 2 * .pi / 8)) / 2
            let progress = 0.45 + 0.4 * wave
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Self.bottom.opacity(0.45), radius: size * 0.12, y: size * 0.04)
                Circle()
                    .stroke(.white.opacity(0.28), lineWidth: size * 0.075)
                    .frame(width: size * 0.56, height: size * 0.56)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(.white, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: size * 0.56, height: size * 0.56)
                Circle()
                    .fill(.white)
                    .frame(width: size * 0.135, height: size * 0.135)
                    .scaleEffect(0.85 + 0.25 * wave)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
