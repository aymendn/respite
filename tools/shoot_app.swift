// Launches the debug build of Respite with launch arguments, waits, then screenshots each of its windows
// into build/shots/app-<name>-<n>.png and quits it. Only that process is touched: an installed copy of
// Respite keeps running. Needs Screen Recording permission for the terminal.
//
// Usage (from the repository root, after scripts/build.sh):
//   swift tools/shoot_app.swift <name> <seconds> [app arguments...]
// Examples:
//   swift tools/shoot_app.swift break 4 -RespiteDebugShow longbreak -appearance light
//   swift tools/shoot_app.swift onboarding-1 3 -hasCompletedOnboarding NO -RespiteOnboardingStep 1
//   swift tools/shoot_app.swift settings 3 -RespiteDebugShow settings -RespiteSettingsPane breakScreen
//   NOACTIVATE=1 swift tools/shoot_app.swift menubar 3 -RespiteDebugShow quicklook
import AppKit

let args = CommandLine.arguments
guard args.count >= 3, let delay = Double(args[2]) else {
    print("usage: swift tools/shoot_app.swift <name> <seconds> [app arguments...]")
    exit(2)
}
let name = args[1]
let appArgs = Array(args.dropFirst(3)) + ["-RespiteDebugNoIdle", "YES"]
let appURL = URL(fileURLWithPath: "build/DerivedData/Build/Products/Debug/Respite.app")
let outDir = URL(fileURLWithPath: "build/shots")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let config = NSWorkspace.OpenConfiguration()
config.createsNewApplicationInstance = true
config.arguments = appArgs
config.activates = true

var launched: NSRunningApplication?
let done = DispatchSemaphore(value: 0)
NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, error in
    if let error { print("launch failed:", error.localizedDescription) }
    launched = app
    done.signal()
}
done.wait()
guard let app = launched else { exit(1) }

Thread.sleep(forTimeInterval: delay)
// NOACTIVATE=1 leaves the app inactive (activating it would close the menu bar panel).
if ProcessInfo.processInfo.environment["NOACTIVATE"] == nil { app.activate() }
Thread.sleep(forTimeInterval: 0.8)

let pid = app.processIdentifier
let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [])
    .filter { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }
var index = 0
for window in windows {
    guard let id = window[kCGWindowNumber as String] as? Int,
          let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
          (bounds["Width"] ?? 0) > 40, (bounds["Height"] ?? 0) > 20 else { continue }
    let out = outDir.appendingPathComponent("app-\(name)-\(index).png").path
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "-o", "-l", String(id), out]
    try? task.run()
    task.waitUntilExit()
    print(out, Int(bounds["Width"] ?? 0), "x", Int(bounds["Height"] ?? 0))
    index += 1
}
if index == 0 { print("no windows found for pid \(pid)") }
app.terminate()
Thread.sleep(forTimeInterval: 0.5)
if !app.isTerminated { app.forceTerminate() }
