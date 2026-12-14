import SwiftUI
import WebKit

/// The sky behind breaks, onboarding and the background picker: a painted sky redrawn as soft dots, the same
/// as the website (one script, `Resources/Sky/sky.js`, with the painting beside it). Blue with white clouds in
/// light appearance; in dark, a twilight sky with stars and a small moon. It eases between the two when the
/// appearance changes. Clouds drift on their own and part around the pointer. It never takes clicks.
/// The script holds still under Reduce Motion and stops drawing while it's off screen.
struct SkyView: NSViewRepresentable {
    /// `nil` follows the view's colour scheme.
    var night: Bool? = nil
    /// Seconds into the sky's own clock, so skies shown side by side aren't in lockstep.
    var time: Double = 30
    /// Show the moon (at night). Off for small tiles, where it would only crowd the clouds.
    var moon = true
    /// Clouds part around the pointer.
    var followsPointer = true
    /// Only the cloud dots, on a clear background: a strip of clouds along the bottom of a panel.
    /// `zoom` below 1 shows the painting smaller, so the strip gets cloud tops rather than solid cloud.
    var bare = false
    var zoom: Double = 1

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = true
        let view = SkyWebView(frame: .zero, configuration: configuration)
        view.followsPointer = followsPointer
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = context.coordinator
        let night = isNight(context)
        context.coordinator.night = night
        // A plain appearance: inside a translucent sidebar the inherited vibrant one keeps the page from drawing.
        view.appearance = NSAppearance(named: night ? .darkAqua : .aqua)
        view.loadHTMLString(Self.page(night: night, time: time, moon: moon, bare: bare, zoom: zoom), baseURL: nil)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let night = isNight(context)
        guard night != context.coordinator.night else { return }
        context.coordinator.night = night
        view.appearance = NSAppearance(named: night ? .darkAqua : .aqua)
        if context.coordinator.loaded { context.coordinator.apply(to: view, instant: false) }
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.loadHTMLString("", baseURL: nil)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func isNight(_ context: Context) -> Bool {
        night ?? (context.environment.colorScheme == .dark)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var night = false
        var loaded = false

        func apply(to view: WKWebView, instant: Bool) {
            view.evaluateJavaScript("Sky.setNight(\(night), \(instant))")
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            // The appearance may have changed while the page was loading.
            apply(to: webView, instant: true)
            if webView.window?.occlusionState.contains(.visible) == true { (webView as? SkyWebView)?.wake() }
        }
    }

    // MARK: Page

    private static func resource(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
    }

    private static let script: String = {
        guard let url = resource("sky", "js"), let source = try? String(contentsOf: url, encoding: .utf8) else {
            NSLog("Respite: sky.js is missing from the app bundle")
            return ""
        }
        return source
    }()

    /// The painting goes in as a data URL: WebGL won't read pixels from a file URL.
    private static let painting: String = {
        guard let url = resource("clouds", "jpg"), let data = try? Data(contentsOf: url) else {
            NSLog("Respite: clouds.jpg is missing from the app bundle")
            return ""
        }
        return "data:image/jpeg;base64," + data.base64EncodedString()
    }()

    private static func page(night: Bool, time: Double, moon: Bool, bare: Bool, zoom: Double) -> String {
        // Big skies keep their upper part open, so the words above the clouds have room.
        let lift = moon && !bare ? 0.1 : 0, zoom = bare ? zoom : moon ? 0.76 : zoom
        let bareOption = bare ? "bare: true, solid: false, gap: 4.5," : ""
        let moonOption = moon && !bare
            ? "moon: function (w, h) { return [w * 0.8, h * 0.2, Math.max(16, Math.min(30, w * 0.02))]; },"
            : ""
        return """
        <!doctype html><html><head><meta charset="utf-8"><style>
        html, body { margin: 0; height: 100%; overflow: hidden; background: transparent; }
        canvas { position: fixed; inset: 0; width: 100%; height: 100%; }
        </style></head><body><canvas id="sky"></canvas>
        <script>\(script)</script>
        <script>
        Sky.mount(document.getElementById("sky"), { src: "\(painting)", anchor: 1, lift: \(lift), zoom: \(zoom), offset: \(time), \(bareOption) \(moonOption) });
        Sky.setNight(\(night), true);
        </script>
        </body></html>
        """
    }

    /// Shown under the web view while it loads, so a break never flashes an empty frame.
    struct Base: View {
        @Environment(\.colorScheme) private var colorScheme
        var body: some View {
            LinearGradient(colors: colorScheme == .dark
                           ? [Color(red: 0.075, green: 0.115, blue: 0.235), Color(red: 0.165, green: 0.205, blue: 0.36)]
                           : [Color(red: 0.19, green: 0.47, blue: 0.71), Color(red: 0.29, green: 0.56, blue: 0.78)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// A web view that is only a picture: clicks, scrolling and focus pass straight through. It still watches
/// the pointer, and hands its position to the sky so the clouds can part around it.
private final class SkyWebView: WKWebView {
    var followsPointer = true
    private var tracking: NSTrackingArea?
    private var occlusion: NSObjectProtocol?

    /// A page loaded while its window was hidden may not notice when the window appears: wake it then.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = nil
        guard let window else { return }
        wake()
        occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                           object: window, queue: .main) { [weak self] _ in
            guard let self, self.window?.occlusionState.contains(.visible) == true else { return }
            self.wake()
        }
    }

    func wake() { evaluateJavaScript("window.Sky && Sky.wake()") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    /// In a translucent sidebar, light-mode vibrancy would blend the pale dots away.
    override var allowsVibrancy: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        guard followsPointer else { return }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) { send(event, on: true) }
    override func mouseEntered(with event: NSEvent) { send(event, on: true) }
    override func mouseExited(with event: NSEvent) { send(event, on: false) }

    private func send(_ event: NSEvent, on: Bool) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let p = convert(event.locationInWindow, from: nil)
        let x = p.x / bounds.width
        let y = isFlipped ? p.y / bounds.height : 1 - p.y / bounds.height
        evaluateJavaScript(String(format: "Sky.pointer(%.4f, %.4f, %@)", x, y, on ? "true" : "false"))
    }
}

/// A band of dot clouds rising from the bottom of a panel (the menu bar panel, the Settings sidebar), on
/// whatever is behind it. The clouds part around the pointer, as on the website.
struct CloudStrip: View {
    var time: Double = 20
    var zoom: Double = 0.55

    var body: some View {
        SkyView(time: time, moon: false, bare: true, zoom: zoom)
            .accessibilityHidden(true)
    }
}

/// The sky with its loading colour underneath: what breaks and onboarding put behind their text.
struct SkyBackground: View {
    var night: Bool? = nil
    var time: Double = 30
    var moon = true
    var followsPointer = true

    var body: some View {
        ZStack {
            SkyView.Base()
            SkyView(night: night, time: time, moon: moon, followsPointer: followsPointer)
        }
    }
}
