import AppKit
import SwiftUI

final class OnboardingWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    var onFinish: (() -> Void)?
    private var finished = false

    init(coordinator: AppCoordinator) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 690),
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
                                                             finish: { [weak self] in self?.finish() }).respiteType())
        // The window decides the size; the view (which extends under the title bar) just fills it.
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setContentSize(NSSize(width: 860, height: 690))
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
    private static let footerHeight: CGFloat = 84

    /// The welcome step shows the sky in full, with the words above the clouds; later steps sit on a
    /// paper card laid over the sky, which stays alive around it.
    private var onSky: Bool { step == 0 }

    var body: some View {
        ZStack {
            SkyBackground(time: 8)
                .ignoresSafeArea()
            RadialGradient(colors: [Theme.skyMist, Theme.skyMist.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 330)
                .scaleEffect(x: 1.5, y: 1)
                .ignoresSafeArea()
                .opacity(onSky ? 1 : 0)
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.paper)
                .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.primary.opacity(0.06)))
                .padding(.horizontal, 28)
                .padding(.top, 40)
                .padding(.bottom, Self.footerHeight)
                .opacity(onSky ? 0 : 1)
                .scaleEffect(onSky ? 0.97 : 1)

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
                .padding(.horizontal, onSky ? 44 : 60)
                .padding(.top, onSky ? 40 : 60)
                .padding(.bottom, onSky ? 0 : 20)

                // The footer sits on the clouds, below the card.
                footer
                    .padding(.horizontal, 30)
                    .frame(height: Self.footerHeight)
                    .foregroundStyle(Theme.skyInk)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .foregroundStyle(onSky ? AnyShapeStyle(Theme.skyInk) : AnyShapeStyle(.primary))
        .animation(.easeInOut(duration: 0.6), value: onSky)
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
                        .fill(i == step ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.22)))
                        .frame(width: i == step ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: step)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            // Solid, like the buttons: on the clouds a translucent pill lost the dots.
            .background(Capsule().fill(Theme.paper).shadow(color: .black.opacity(0.22), radius: 10, y: 3))

            HStack {
                Button("Back") { go(-1) }
                    .buttonStyle(GlassButtonStyle(solid: true))
                    .opacity(step == 0 ? 0 : 1)
                    .disabled(step == 0)

                Spacer()

                Button {
                    if step == stepCount - 1 { finish() } else { go(1) }
                } label: {
                    Text(primaryTitle).frame(minWidth: 110)
                }
                .buttonStyle(GlassButtonStyle(prominent: true, size: .large, solid: true))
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
            .blur(radius: x == 0 ? 0 : 6)
            .opacity(x == 0 ? 1 : 0)
    }
}

struct StepHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.title(32))
                .tracking(-0.6)
            Text(subtitle)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.7))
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
            RespiteMark(size: 96)
                .reveal(appeared, blur: 10, y: 10, scale: 0.9)
            VStack(spacing: 12) {
                Text("Welcome to Respite")
                    .font(.title(46))
                    .tracking(-1)
                Text("Focus in calm stretches, rest on time, and end the day feeling better than you started.")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.skySub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .reveal(appeared, blur: 6, y: 10, scale: 1)
        }
        .padding(.bottom, 90)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.15)) { appeared = true }
        }
    }
}

// MARK: - Step 2: Rhythm

struct RhythmStep: View {
    @Bindable var prefs: Preferences

    var body: some View {
        VStack(spacing: 22) {
            StepHeader(title: "Pick your rhythm",
                       subtitle: "How long do you want to focus, and how long should you rest? You can change this any time from the menu bar.")
                .cascade(0)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(FocusMode.allCases.enumerated()), id: \.element) { index, mode in
                    ModeCard(mode: mode, rhythm: mode.preset ?? prefs.rhythm, selected: prefs.mode == mode) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { prefs.apply(mode) }
                    }
                    .cascade(1 + index)
                }
            }
            .frame(maxWidth: 620)
            RhythmTuner(prefs: prefs)
                .frame(maxWidth: 620)
                .cascade(5)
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
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.12))))
                    .foregroundStyle(selected ? AnyShapeStyle(Preferences.shared.appColor.onColor(dark: colorScheme == .dark)) : AnyShapeStyle(.primary))
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title).font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(Preferences.summary(rhythm))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.8))
                    Text(mode.blurb)
                        .font(.system(size: 11.5, design: .rounded))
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
        .font(.system(size: 13, weight: .medium, design: .rounded))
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
                .cascade(0)
            HStack(spacing: 16) {
                WellnessCard(kind: .posture, title: "Posture", detail: "A reminder to sit tall and relax your shoulders.",
                             enabled: $prefs.postureEnabled, minutes: $prefs.postureMinutes,
                             options: [10, 15, 20, 30, 45, 60]) { coordinator.previewWellness(.posture) }
                .cascade(1)
                WellnessCard(kind: .blink, title: "Blink", detail: "Screens make us blink less. This brings it back.",
                             enabled: $prefs.blinkEnabled, minutes: $prefs.blinkMinutes,
                             options: [5, 10, 15, 20, 30]) { coordinator.previewWellness(.blink) }
                .cascade(2)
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
                // The nudge over a plain sky: the window's clouds are already all around it.
                SkyView.Base()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .saturation(enabled ? 1 : 0.2)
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
                    Text(title).font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                .toggleStyle(.switch)
                .tint(Theme.accent)
                Text(detail)
                    .font(.system(size: 12, design: .rounded))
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
            RespiteMark(size: 60).cascade(0, y: 0)
            StepHeader(title: "You're all set", subtitle: summary).cascade(1)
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
            .cascade(2)
        }
    }

    private var summary: String {
        var text = "Focus for \(prefs.focusMinutes) min, then rest for \(TimeFormat.words(prefs.shortBreakDuration))."
        if prefs.longBreaksEnabled {
            let ordinal = NumberFormatter.localizedString(from: prefs.longBreakEvery as NSNumber, number: .ordinal)
            text += " Every \(ordinal) break is a \(prefs.longBreakMinutes) min long break."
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
                Text(title).font(.system(size: 13.5, weight: .semibold, design: .rounded))
                Text(detail).font(.system(size: 11.5, design: .rounded)).foregroundStyle(.primary.opacity(0.65))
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
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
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
