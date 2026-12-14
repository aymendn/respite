import AppKit
@preconcurrency import ScreenCaptureKit
import ServiceManagement

// MARK: - Sound

enum SoundEffect: String {
    case breakStart = "respite-break-start"
    case breakEnd = "respite-break-end"
    case headsUp = "respite-heads-up"
    case posture = "respite-posture"
    case blink = "respite-blink"
    case step = "respite-step"
    case ready = "respite-ready"
}

final class SoundPlayer {
    private let prefs: Preferences
    private var cache: [SoundEffect: NSSound] = [:]
    private var playing: [NSSound] = []

    init(prefs: Preferences) {
        self.prefs = prefs
    }

    func play(_ effect: SoundEffect, volume scale: Double = 1, force: Bool = false) {
        guard prefs.soundsEnabled || force else { return }
        if cache[effect] == nil {
            cache[effect] = NSSound(named: NSSound.Name(effect.rawValue))
        }
        guard let sound = cache[effect]?.copy() as? NSSound else { return }
        sound.volume = Float(max(0, min(1, prefs.volume * scale)))
        playing.removeAll { !$0.isPlaying }
        playing.append(sound)
        sound.play()
    }
}

// MARK: - Screen recording / desktop snapshot

enum DesktopSnapshotter {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult
    static func requestAccess() -> Bool { CGRequestScreenCaptureAccess() }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// One still image per display, in points. Empty when not allowed or on failure.
    static func capture() async -> [CGDirectDisplayID: CGImage] {
        guard isAllowed else { return [:] }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            var result: [CGDirectDisplayID: CGImage] = [:]
            for display in content.displays {
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let config = SCStreamConfiguration()
                config.width = display.width
                config.height = display.height
                config.showsCursor = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                result[display.displayID] = image
            }
            return result
        } catch {
            NSLog("Respite: desktop snapshot failed: \(error.localizedDescription)")
            return [:]
        }
    }
}

// MARK: - Lock screen

enum ScreenLocker {
    private typealias LockFunction = @convention(c) () -> Int32

    private static let function: LockFunction? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: LockFunction.self)
    }()

    static var isAvailable: Bool { function != nil }

    static func lock() {
        _ = function?()
    }
}

// MARK: - Launch at login

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
