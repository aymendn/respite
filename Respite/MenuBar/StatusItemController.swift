import AppKit
import Observation

/// The menu bar item: a small progress ring plus the live focus timer.
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: FocusEngine
    private let prefs: Preferences
    private let onClick: (NSStatusBarButton) -> Void
    private var lastTitle = ""
    private var lastGlyph: MenuBarIcon.Glyph?

    init(engine: FocusEngine, prefs: Preferences, onClick: @escaping (NSStatusBarButton) -> Void) {
        self.engine = engine
        self.prefs = prefs
        self.onClick = onClick
        super.init()
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            button.setAccessibilityLabel("Respite")
        }
        observe()
    }

    var button: NSStatusBarButton? { item.button }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        onClick(sender)
    }

    /// Brief pulse after onboarding so people notice where Respite lives.
    func celebrate() {
        guard let button = item.button else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            button.animator().alphaValue = 0.3
        } completionHandler: {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                button.animator().alphaValue = 1
            }
        }
    }

    private func observe() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func update() {
        guard let button = item.button else { return }
        let style = prefs.menuBarStyle
        let glyph: MenuBarIcon.Glyph
        var title: String

        switch engine.phase {
        case .focusing:
            if engine.isAway {
                glyph = .away
                title = style == .iconOnly ? "" : "Away"
            } else {
                glyph = .ring((engine.focusProgress * 40).rounded() / 40)
                switch style {
                case .remaining: title = TimeFormat.menuBar(engine.focusRemaining)
                case .elapsed: title = TimeFormat.menuBar(engine.focusElapsed)
                case .iconOnly: title = ""
                }
            }
        case .onBreak(let s):
            glyph = .rest((s.progress * 40).rounded() / 40)
            title = style == .iconOnly ? "" : TimeFormat.menuBar(s.remaining)
        case .paused:
            glyph = .pause
            title = ""
        }

        if glyph != lastGlyph {
            button.image = MenuBarIcon.image(glyph)
            lastGlyph = glyph
        }
        if title != lastTitle {
            button.title = title.isEmpty ? "" : " \(title)"
            lastTitle = title
        }
    }
}

enum MenuBarIcon {
    enum Glyph: Equatable {
        case ring(Double)
        case rest(Double)
        case pause
        case away
    }

    static func image(_ glyph: Glyph) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let inset = rect.insetBy(dx: 1.8, dy: 1.8)
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = inset.width / 2

            let track = NSBezierPath(ovalIn: inset)
            track.lineWidth = 1.6
            NSColor.black.withAlphaComponent(0.32).setStroke()
            track.stroke()

            func arc(_ progress: Double, width: CGFloat) {
                guard progress > 0.01 else { return }
                let path = NSBezierPath()
                path.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * progress, clockwise: true)
                path.lineWidth = width
                path.lineCapStyle = .round
                NSColor.black.setStroke()
                path.stroke()
            }

            switch glyph {
            case .ring(let p):
                arc(p, width: 2)
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: center.x - 1.7, y: center.y - 1.7, width: 3.4, height: 3.4)).fill()
            case .rest(let p):
                // Remaining break time drains away; a soft filled core means "resting".
                arc(1 - p, width: 2)
                NSColor.black.withAlphaComponent(0.85).setFill()
                NSBezierPath(ovalIn: inset.insetBy(dx: radius * 0.5, dy: radius * 0.5)).fill()
            case .pause:
                NSColor.black.setFill()
                NSBezierPath(roundedRect: NSRect(x: center.x - 2.8, y: center.y - 3, width: 2, height: 6), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: center.x + 0.8, y: center.y - 3, width: 2, height: 6), xRadius: 1, yRadius: 1).fill()
            case .away:
                // A small crescent moon: the timer is resting while you're away.
                let moon = NSBezierPath(ovalIn: NSRect(x: center.x - 3.6, y: center.y - 3.6, width: 7.2, height: 7.2))
                let bite = NSBezierPath(ovalIn: NSRect(x: center.x - 1.6, y: center.y - 1.9, width: 7.2, height: 7.2))
                NSGraphicsContext.saveGraphicsState()
                moon.addClip()
                let crescent = NSBezierPath()
                crescent.append(moon)
                crescent.append(bite)
                crescent.windingRule = .evenOdd
                NSColor.black.setFill()
                crescent.fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
