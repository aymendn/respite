import SwiftUI
import AppKit

/// A deliberately small palette: cool neutrals, plus one natural accent (sky blue by default).
enum Theme {
    /// Near-black ink for glyphs drawn on light surfaces.
    static let ink = Color(red: 0.10, green: 0.10, blue: 0.13)
    /// The app colour the user picked (Settings → General). Sky blue by default.
    /// Reading it inside a view body makes that view follow changes.
    static var accent: Color { Preferences.shared.appColor.color }
    /// Neutral tile behind small icons.
    static let tile = Color.primary.opacity(0.1)

    /// A colour that resolves differently in dark and light appearance.
    static func adaptive(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Recessed area on top of a scene (darker in dark mode, lighter in light mode).
    static let well = adaptive(dark: NSColor.black.withAlphaComponent(0.22), light: NSColor.white.withAlphaComponent(0.5))
    /// Wash over a backdrop so text stays readable.
    static let scrim = adaptive(dark: NSColor.black.withAlphaComponent(0.26), light: NSColor.white.withAlphaComponent(0.32))
    /// Soft shadow behind large text on busy backgrounds.
    static let textShadow = adaptive(dark: NSColor.black.withAlphaComponent(0.25), light: NSColor.white.withAlphaComponent(0.45))
    /// Warm tone, used only where something should feel gentle (posture orb ripple, sounds UI).
    static let warm = Color(red: 0.98, green: 0.78, blue: 0.66)

    /// The page behind cards and windows (matches the website): cool off-white by day, twilight navy by night.
    static let paper = adaptive(dark: NSColor(srgbRed: 0.078, green: 0.106, blue: 0.180, alpha: 1),
                                light: NSColor(srgbRed: 0.957, green: 0.965, blue: 0.976, alpha: 1))
    /// Text over the sky: white by day, soft ivory by night.
    static let skyInk = adaptive(dark: NSColor(srgbRed: 0.957, green: 0.949, blue: 0.918, alpha: 1),
                                 light: NSColor.white)
    /// Secondary text over the sky.
    static let skySub = adaptive(dark: NSColor(srgbRed: 0.824, green: 0.851, blue: 0.902, alpha: 1),
                                 light: NSColor.white.withAlphaComponent(0.92))
    /// A soft wash behind text and buttons on the sky: deep blue, a little lighter by day.
    static let skyMist = adaptive(dark: NSColor(srgbRed: 0.05, green: 0.08, blue: 0.18, alpha: 0.6),
                                  light: NSColor(srgbRed: 0.06, green: 0.22, blue: 0.40, alpha: 0.36))
    /// The shadow that lifts white text off the clouds.
    static let skyShadow = adaptive(dark: NSColor.black.withAlphaComponent(0.3),
                                    light: NSColor(srgbRed: 0.04, green: 0.16, blue: 0.32, alpha: 0.35))
}

/// Respite's type: Averia Serif Libre for titles (bundled, SIL Open Font License), SF Rounded for everything else.
enum Typeface {
    private static let files = ["AveriaSerifLibre-Regular", "AveriaSerifLibre-Bold", "AveriaSerifLibre-Italic", "AveriaSerifLibre-BoldItalic"]

    /// Makes the bundled title fonts available to this process. Call once at launch.
    static func register() {
        for name in files {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else {
                NSLog("Respite: font \(name) is missing from the app bundle")
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    /// A title in Averia Serif Libre. Keep it for display sizes (about 20 pt and up); it softens when small.
    static func title(_ size: CGFloat, bold: Bool = true, italic: Bool = false) -> Font {
        let face = bold ? (italic ? "AveriaSerifLibre-BoldItalic" : "AveriaSerifLibre-Bold")
                        : (italic ? "AveriaSerifLibre-Italic" : "AveriaSerifLibre-Regular")
        return .custom(face, fixedSize: size)
    }
}

extension View {
    /// Respite's text style for a window: SF Rounded by default (titles use Averia through `Font.title`).
    /// Not `fontDesign(.rounded)`: that would also replace the custom title font.
    func respiteType() -> some View { font(.system(size: 13, design: .rounded)) }
}

/// The app colour choices: a few calm, natural tones, each tuned for light and dark mode.
enum AppColor: String, CaseIterable, Identifiable {
    case sky, sage, sun, clay, lavender, graphite
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    /// (light mode, dark mode) as sRGB hex. Light-mode tones are deep enough for white text on them;
    /// dark-mode tones are soft and pale, so they never glow on a dark surface.
    private var hex: (light: UInt32, dark: UInt32) {
        switch self {
        case .sage: (0x2F6B48, 0x82B892)
        case .sky: (0x2F72AE, 0x7FB2E0)
        case .sun: (0x8A6A1C, 0xE2C27A)
        case .clay: (0xA65A38, 0xE19D7C)
        case .lavender: (0x625596, 0xB3A9E2)
        case .graphite: (0x4C5550, 0xAEB5B0)
        }
    }

    var nsColor: NSColor {
        let (light, dark) = hex
        return NSColor(name: NSColor.Name("Respite.\(rawValue)")) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    /// A darker shade of this colour for text and icons on a faint tint of itself.
    /// Darkened more in light mode, less in dark mode so it stays readable on dark backgrounds.
    func shade(dark: Bool) -> Color {
        tone(dark: dark, toward: .black, by: dark ? 0.15 : 0.35)
    }

    /// This colour (as it looks in the given appearance) blended toward another colour.
    func tone(dark: Bool, toward other: NSColor, by fraction: CGFloat) -> Color {
        var result = nsColor
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let base = nsColor.usingColorSpace(.sRGB) ?? nsColor
            result = base.blended(withFraction: fraction, of: other) ?? base
        }
        return Color(nsColor: result)
    }

    /// Text/glyph colour that reads well on a fill of this colour, in the given appearance.
    func onColor(dark: Bool) -> Color {
        var luminance: CGFloat = 0
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        appearance.performAsCurrentDrawingAppearance {
            if let c = nsColor.usingColorSpace(.sRGB) {
                luminance = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
            }
        }
        return luminance > 0.55 ? Color(red: 0.05, green: 0.12, blue: 0.2) : .white
    }
}

enum TimeFormat {
    /// "04:59", "1:02:03" — used for big countdowns.
    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    /// "4:59", "1:02:03" — compact, for the menu bar.
    static func menuBar(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// "20 sec", "5 min", "1 hr 30 min".
    static func words(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s < 60 { return "\(s) sec" }
        let m = s / 60, r = s % 60
        if m < 60 { return r == 0 ? "\(m) min" : "\(m) min \(r) sec" }
        let h = m / 60, rm = m % 60
        return rm == 0 ? "\(h) hr" : "\(h) hr \(rm) min"
    }

    /// "1h 12m", "12m", "45s".
    static func compact(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s < 60 { return "\(s)s" }
        let m = s / 60
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
}

/// Blur + fade + scale used for every staged entrance.
struct Reveal: ViewModifier {
    var shown: Bool
    var blur: CGFloat = 14
    var y: CGFloat = 0
    var scale: CGFloat = 0.97

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown ? 0 : blur)
            .scaleEffect(shown ? 1 : scale)
            .offset(y: shown ? 0 : y)
    }
}

extension View {
    func reveal(_ shown: Bool, blur: CGFloat = 14, y: CGFloat = 0, scale: CGFloat = 0.97) -> some View {
        modifier(Reveal(shown: shown, blur: blur, y: y, scale: scale))
    }

    /// Drifts in on appear, a beat after the item before it: `order` 0, 1, 2… staggers a group calmly.
    /// `quick` is for places people open to glance and click, like the menu bar panel.
    func cascade(_ order: Int, y: CGFloat = 8, quick: Bool = false) -> some View {
        modifier(Cascade(order: order, y: y, quick: quick))
    }
}

/// A soft rise-and-focus entrance on first appearance. Under Reduce Motion it only fades.
struct Cascade: ViewModifier {
    var order: Int
    var y: CGFloat
    var quick = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .reveal(shown, blur: reduceMotion ? 0 : 4, y: reduceMotion ? 0 : y, scale: 1)
            .onAppear {
                guard !shown else { return }
                let animation: Animation = quick
                    ? .spring(response: 0.3, dampingFraction: 0.9).delay(Double(order) * 0.025)
                    : .spring(response: 0.75, dampingFraction: 0.9).delay(0.06 + Double(order) * 0.07)
                withAnimation(animation) { shown = true }
            }
    }
}

/// Liquid Glass on macOS 26+, a material capsule before that.
struct GlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.primary.opacity(0.16)))
        }
    }
}

struct GlassButtonStyle: ButtonStyle {
    enum Size { case small, regular, large }
    var prominent = false
    var size: Size = .regular
    /// Opaque, with a soft shadow: for buttons resting on busy clouds, where glass would vanish.
    var solid = false

    func makeBody(configuration: Configuration) -> some View {
        GlassButtonBody(configuration: configuration, prominent: prominent, size: size, solid: solid)
    }

    private struct GlassButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let size: Size
        let solid: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var colorScheme
        @State private var hovering = false

        var body: some View {
            let (font, h, v): (CGFloat, CGFloat, CGFloat) = switch size {
            case .small: (12, 11, 6)
            case .regular: (13, 15, 8)
            case .large: (15, 20, 11)
            }
            configuration.label
                .font(.system(size: font, weight: .semibold, design: .rounded))
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, h)
                .padding(.vertical, v)
                .foregroundStyle((prominent ? Preferences.shared.appColor.onColor(dark: colorScheme == .dark) : Color.primary)
                    .opacity(isEnabled ? 1 : 0.55))
                .background {
                    if solid {
                        Capsule()
                            .fill(prominent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.paper))
                            .overlay(Capsule().fill(Color.white.opacity(hovering ? 0.08 : 0)))
                            .shadow(color: .black.opacity(0.22), radius: 10, y: 3)
                    } else {
                        Capsule().fill(prominent ? AnyShapeStyle(Theme.accent.opacity(hovering ? 0.95 : 0.85))
                                                 : AnyShapeStyle(Color.primary.opacity(hovering ? 0.12 : 0.06)))
                            .modifier(GlassCapsule())
                    }
                }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.15), value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}

/// Dark rounded panel used by the menu bar popover, heads-up card and pills.
struct PanelBackground: View {
    var radius: CGFloat = 24

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            VisualEffectView(material: .popover, blending: .behindWindow)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.1), lineWidth: 1))
    }
}

struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.2)))
    }
}

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 2
    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.25), lineWidth: lineWidth)
            Circle().trim(from: 0, to: progress)
                .stroke(.primary, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Icon tile used in settings rows and the menu popover (like a System Settings icon).
struct IconTile: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 22
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold, design: .rounded))
            .foregroundStyle(colors == [Theme.tile] ? Color.primary : Color.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)))
    }
}

extension NSScreen {
    static var withMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main
    }

    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Borderless floating panel that never steals focus.
final class FloatingPanel: NSPanel {
    var allowsKey = false

    init(size: NSSize, level: NSWindow.Level, clickThrough: Bool) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        self.level = level
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = clickThrough
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}
