import AppKit
import SwiftUI

final class OnboardingWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    var onFinish: (() -> Void)?
    private var finished = false

    init(coordinator: AppCoordinator) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 580),
                          styleMask: [.titled, .closable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Respite"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        let hosting = NSHostingView(rootView: OnboardingView(prefs: coordinator.prefs, coordinator: coordinator,
                                                             finish: { [weak self] in self?.finish() }))
        // The window decides the size; the view (which extends under the title bar) just fills it.
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setContentSize(NSSize(width: 800, height: 580))
        window.center()
        window.delegate = self
    }

    func show() {
        NSApp.activate()
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            window.animator().alphaValue = 1
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            window.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.window.orderOut(nil)
        }
        onFinish?()
    }

    /// Closing the window early still starts Respite with whatever was chosen.
    func windowWillClose(_ notification: Notification) {
        guard !finished else { return }
        finished = true
        onFinish?()
    }
}

struct OnboardingView: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator
    let finish: () -> Void

    @State private var step = max(0, min(3, UserDefaults.standard.integer(forKey: "RespiteOnboardingStep")))
    private let stepCount = 4

    var body: some View {
        ZStack {
            AuroraBackground(warmth: 0.4)
                .ignoresSafeArea()
            LinearGradient(colors: [.clear, Theme.scrim], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    stepView
                        .id(step)
                        .transition(.asymmetric(
                            insertion: .modifier(active: StepTransition(x: 40), identity: StepTransition(x: 0)),
                            removal: .modifier(active: StepTransition(x: -40), identity: StepTransition(x: 0))
                        ))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                footer
            }
            .padding(.horizontal, 44)
            .padding(.top, 40)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .foregroundStyle(.primary)
    }

    @ViewBuilder
    private var stepView: some View {
        switch step {
        case 0: WelcomeStep()
        case 1: RhythmStep(prefs: prefs)
        case 2: WellnessStep(prefs: prefs, coordinator: coordinator)
        default: ReadyStep(prefs: prefs, coordinator: coordinator)
        }
    }

    /// Dots are centred on the window regardless of the buttons' widths: they sit in their own
    /// layer, and the buttons are laid out on top at the edges.
    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(0..<stepCount, id: \.self) { i in
                    Capsule()
                        .fill(.primary.opacity(i == step ? 0.95 : 0.28))
                        .frame(width: i == step ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: step)

            HStack {
                Button("Back") { go(-1) }
                    .buttonStyle(GlassButtonStyle())
                    .opacity(step == 0 ? 0 : 1)
                    .disabled(step == 0)

                Spacer()

                Button {
                    if step == stepCount - 1 { finish() } else { go(1) }
                } label: {
                    Text(primaryTitle).frame(minWidth: 110)
                }
                .buttonStyle(GlassButtonStyle(prominent: true, size: .large))
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var primaryTitle: String {
        switch step {
        case 0: "Get started"
        case stepCount - 1: "Start focusing"
        default: "Continue"
        }
    }

    private func go(_ delta: Int) {
        coordinator.sounds.play(.step, volume: 0.8)
        withAnimation(.spring(response: 0.55, dampingFraction: 0.88)) {
            step = max(0, min(stepCount - 1, step + delta))
        }
    }
}

struct StepTransition: ViewModifier {
    var x: CGFloat
    func body(content: Content) -> some View {
        content
            .offset(x: x)
            .blur(radius: x == 0 ? 0 : 12)
            .opacity(x == 0 ? 1 : 0)
    }
}

struct StepHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 32, weight: .bold, design: .rounded))
            Text(subtitle)
                .font(.system(size: 15))
                .foregroundStyle(.primary.opacity(0.75))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
        }
    }
}

// MARK: - Step 1: Welcome

struct WelcomeStep: View {
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 22) {
            RespiteMark(size: 128)
                .reveal(appeared, blur: 20, scale: 0.7)
            VStack(spacing: 10) {
                Text("Welcome to Respite")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text("Focus in calm stretches, rest on time, and end the day feeling better than you started.")
                    .font(.system(size: 16))
                    .foregroundStyle(.primary.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            .reveal(appeared, blur: 12, y: 10)

            HStack(spacing: 10) {
                FeatureChip(symbol: "timer", text: "Focus timer in your menu bar")
                FeatureChip(symbol: "display", text: "Gentle full-screen breaks")
                FeatureChip(symbol: "heart.fill", text: "Posture & blink nudges")
            }
            .reveal(appeared, blur: 8, y: 16)
        }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.15)) { appeared = true }
        }
    }
}

struct FeatureChip: View {
    let symbol: String
    let text: String
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(.primary.opacity(0.1)))
            .overlay(Capsule().strokeBorder(.primary.opacity(0.14)))
    }
}


// MARK: - Step 2: Rhythm

struct RhythmStep: View {
    @Bindable var prefs: Preferences

    var body: some View {
        VStack(spacing: 22) {
            StepHeader(title: "Pick your rhythm",
                       subtitle: "How long do you want to focus, and how long should you rest? You can change this any time from the menu bar.")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(FocusMode.allCases) { mode in
                    ModeCard(mode: mode, rhythm: mode.preset ?? prefs.rhythm, selected: prefs.mode == mode) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { prefs.apply(mode) }
                    }
                }
            }
            .frame(maxWidth: 620)
            RhythmTuner(prefs: prefs)
                .frame(maxWidth: 620)
        }
    }
}

struct ModeCard: View {
    let mode: FocusMode
    let rhythm: Rhythm
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.12))))
                    .foregroundStyle(selected ? AnyShapeStyle(Preferences.shared.appColor.onColor(dark: colorScheme == .dark)) : AnyShapeStyle(.primary))
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title).font(.system(size: 15, weight: .semibold))
                    Text(Preferences.summary(rhythm))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.8))
                    Text(mode.blurb)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.primary.opacity(selected ? 0.16 : (hovering ? 0.1 : 0.06))))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Theme.accent : Color.primary.opacity(0.1), lineWidth: selected ? 1.5 : 1))
            .scaleEffect(selected ? 1.0 : 0.985)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

/// Fine-tuning controls shared by onboarding and settings.
struct RhythmTuner: View {
    @Bindable var prefs: Preferences

    static let breakOptions = [15, 20, 30, 45, 60, 120, 180, 300, 600, 900]
    static let longOptions = [3, 5, 10, 15, 20, 30]

    private func binding<T>(_ keyPath: ReferenceWritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { prefs[keyPath: keyPath] },
                set: { prefs[keyPath: keyPath] = $0; prefs.syncModeWithRhythm() })
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                Stepper(value: binding(\.focusMinutes), in: 5...180, step: 5) {
                    Label("Focus \(prefs.focusMinutes) min", systemImage: "bolt.fill")
                }
                Picker(selection: binding(\.shortBreakSeconds)) {
                    ForEach(Self.withCurrent(Self.breakOptions, prefs.shortBreakSeconds), id: \.self) {
                        Text(TimeFormat.words(TimeInterval($0))).tag($0)
                    }
                } label: {
                    Label("Break", systemImage: "leaf.fill")
                }
                .fixedSize()
            }
            HStack(spacing: 12) {
                Toggle(isOn: binding(\.longBreaksEnabled)) {
                    Text("Long break")
                }
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .controlSize(.small)
                Group {
                    Stepper("every \(prefs.longBreakEvery) sessions", value: binding(\.longBreakEvery), in: 2...8)
                    Picker("for", selection: binding(\.longBreakMinutes)) {
                        ForEach(Self.withCurrent(Self.longOptions, prefs.longBreakMinutes), id: \.self) {
                            Text("\($0) min").tag($0)
                        }
                    }
                    .fixedSize()
                }
                .disabled(!prefs.longBreaksEnabled)
                .opacity(prefs.longBreaksEnabled ? 1 : 0.45)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.well))
    }

    static func withCurrent(_ options: [Int], _ current: Int) -> [Int] {
        Array(Set(options + [current])).sorted()
    }
}

// MARK: - Step 3: Wellness

struct WellnessStep: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator

    var body: some View {
        VStack(spacing: 24) {
            StepHeader(title: "Care beyond your eyes",
                       subtitle: "Small nudges between breaks. They float by for a few seconds and never block a click.")
            HStack(spacing: 16) {
                WellnessCard(kind: .posture, title: "Posture", detail: "A reminder to sit tall and relax your shoulders.",
                             enabled: $prefs.postureEnabled, minutes: $prefs.postureMinutes,
                             options: [10, 15, 20, 30, 45, 60]) { coordinator.previewWellness(.posture) }
                WellnessCard(kind: .blink, title: "Blink", detail: "Screens make us blink less. This brings it back.",
                             enabled: $prefs.blinkEnabled, minutes: $prefs.blinkMinutes,
                             options: [5, 10, 15, 20, 30]) { coordinator.previewWellness(.blink) }
            }
            .frame(maxWidth: 620)
        }
    }
}

struct WellnessCard: View {
    let kind: WellnessKind
    let title: String
    let detail: String
    @Binding var enabled: Bool
    @Binding var minutes: Int
    let options: [Int]
    let preview: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.well)
                WellnessGlyphPreview(kind: kind, size: 70)
                    .saturation(enabled ? 1 : 0)
                    .opacity(enabled ? 1 : 0.5)
            }
            .frame(height: 130)
            .overlay(alignment: .topTrailing) {
                Button("Try it", action: preview)
                    .buttonStyle(GlassButtonStyle(size: .small))
                    .padding(8)
            }

            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $enabled) {
                    Text(title).font(.system(size: 16, weight: .semibold))
                }
                .toggleStyle(.switch)
                .tint(Theme.accent)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Picker("Every", selection: $minutes) {
                ForEach(RhythmTuner.withCurrent(options, minutes), id: \.self) { Text("\($0) minutes").tag($0) }
            }
            .disabled(!enabled)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.primary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.1)))
        .animation(.easeOut(duration: 0.2), value: enabled)
    }
}

// MARK: - Step 4: Ready

struct ReadyStep: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator

    var body: some View {
        VStack(spacing: 18) {
            RespiteMark(size: 60)
            StepHeader(title: "You're all set", subtitle: summary)
            VStack(spacing: 0) {
                SetupRow(symbol: "paintpalette.fill", colors: [Theme.accent],
                         title: "Make it yours",
                         detail: "Your Respite colour.") {
                    AppColorPicker(selection: $prefs.appColor)
                }
                Divider().overlay(.primary.opacity(0.08))
                ScreenRecordingRow()
                Divider().overlay(.primary.opacity(0.08))
                LoginItemRow()
                Divider().overlay(.primary.opacity(0.08))
                SetupRow(symbol: "play.rectangle.fill", colors: [Theme.tile],
                         title: "See what a break looks like",
                         detail: "A 12-second preview. Press esc twice to leave early.") {
                    Button("Preview") { coordinator.previewBreak() }
                        .buttonStyle(GlassButtonStyle(size: .small))
                }
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.well))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.1)))
            .frame(maxWidth: 600)
        }
    }

    private var summary: String {
        var text = "Focus for \(prefs.focusMinutes) min, then rest for \(TimeFormat.words(prefs.shortBreakDuration))."
        if prefs.longBreaksEnabled {
            text += " Every \(prefs.longBreakEvery)th break is a \(prefs.longBreakMinutes) min long break."
        }
        return text + " Your timer lives in the menu bar."
    }
}

struct SetupRow<Trailing: View>: View {
    let symbol: String
    let colors: [Color]
    let title: String
    let detail: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, colors: colors, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(detail).font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

/// Screen Recording lets breaks start from a snapshot of the real desktop.
struct ScreenRecordingRow: View {
    @State private var allowed = DesktopSnapshotter.isAllowed
    @State private var asked = false

    var body: some View {
        SetupRow(symbol: "rectangle.dashed.and.paperclip", colors: [Theme.tile],
                 title: "Melt your desktop into each break",
                 detail: "Needs Screen Recording. One still image per display at the start of a break, never saved or sent.") {
            if allowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.85))
            } else if asked {
                Button("Open Settings") { DesktopSnapshotter.openPrivacySettings() }
                    .buttonStyle(GlassButtonStyle(size: .small))
            } else {
                Button("Allow") {
                    asked = true
                    allowed = DesktopSnapshotter.requestAccess()
                    if allowed { Preferences.shared.breakBackground = .desktop }
                }
                .buttonStyle(GlassButtonStyle(prominent: true, size: .small))
            }
        }
        .task {
            // The system may grant access while we're open; keep the row current, and switch
            // breaks to Blurred desktop once it's granted (that's what this row offers).
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let now = DesktopSnapshotter.isAllowed
                if now && !allowed && asked { Preferences.shared.breakBackground = .desktop }
                allowed = now
            }
        }
    }
}

struct LoginItemRow: View {
    @State private var enabled = LoginItem.isEnabled
    @State private var error: String?

    var body: some View {
        SetupRow(symbol: "power", colors: [Theme.tile], title: "Open at login",
                 detail: error ?? "Start Respite automatically when you log in.") {
            Toggle("", isOn: Binding(get: { enabled }, set: { value in
                error = LoginItem.set(value)
                enabled = LoginItem.isEnabled
            }))
            .toggleStyle(.switch)
                .tint(Theme.accent)
            .labelsHidden()
        }
    }
}
