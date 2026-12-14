import AppKit
import SwiftUI

@Observable
final class SettingsSelection {
    var pane: SettingsPane? = SettingsPane(rawValue: UserDefaults.standard.string(forKey: "RespiteSettingsPane") ?? "") ?? .focus
}

/// Native AppKit split view (sidebar + content) hosting plain SwiftUI forms, with a toolbar
/// so the window gets the system's own sidebar and title-bar treatment.
final class SettingsWindowController {
    let window: NSWindow
    private let selection = SettingsSelection()

    init(coordinator: AppCoordinator) {
        let sidebar = NSHostingController(rootView: SettingsSidebar(selection: selection).respiteType())
        sidebar.sizingOptions = []
        let detail = NSHostingController(rootView: SettingsDetail(selection: selection, prefs: coordinator.prefs,
                                                                  engine: coordinator.engine, coordinator: coordinator).respiteType())
        detail.sizingOptions = []

        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 215
        sidebarItem.maximumThickness = 240
        sidebarItem.canCollapse = false
        let contentItem = NSSplitViewItem(viewController: detail)
        contentItem.minimumThickness = 460
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(contentItem)

        window = NSWindow(contentViewController: split)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbar = NSToolbar(identifier: "RespiteSettings")
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 720, height: 540))
        window.contentMinSize = NSSize(width: 660, height: 440)
        window.center()
        observeTitle()
    }

    private func observeTitle() {
        withObservationTracking {
            window.title = (selection.pane ?? .focus).title
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTitle() }
        }
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case focus, alerts, wellness, breakScreen, general, today, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: "Focus & Breaks"
        case .alerts: "Alerts"
        case .wellness: "Wellness"
        case .breakScreen: "Break Screen"
        case .general: "General"
        case .today: "Today"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .focus: "timer"
        case .alerts: "bell.badge.fill"
        case .wellness: "heart.fill"
        case .breakScreen: "display"
        case .general: "gearshape.fill"
        case .today: "chart.bar.fill"
        case .about: "info.circle.fill"
        }
    }

}

/// Minimal sidebar with our own selection style (the system highlight can't be restyled):
/// selected = app colour at ~8% behind, text and icon in a darker shade of it; others unchanged.
struct SettingsSidebar: View {
    @Bindable var selection: SettingsSelection

    var body: some View {
        // Clouds rise along the bottom of the sidebar, below the pages. Stacked under the list rather than
        // over it: the list is an AppKit scroll view and would cover the clouds' web view.
        VStack(spacing: 0) {
            list
            CloudStrip(time: 18, zoom: 0.8)
                .frame(height: 110)
                .frame(maxWidth: .infinity)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var list: some View {
        List {
            HStack(spacing: 8) {
                RespiteMark(size: 22)
                Text("Respite").font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .padding(.leading, 8)
            .padding(.top, 2)
            .padding(.bottom, 8)
            .listRowSeparator(.hidden)
            .selectionDisabled()
            ForEach(SettingsPane.allCases) { item in
                SidebarRow(item: item, selected: (selection.pane ?? .focus) == item) {
                    selection.pane = item
                }
                .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.sidebar)
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand { direction in
            // Arrow keys still move through the pages.
            let all = SettingsPane.allCases
            guard let index = all.firstIndex(of: selection.pane ?? .focus) else { return }
            switch direction {
            case .up: selection.pane = all[max(0, index - 1)]
            case .down: selection.pane = all[min(all.count - 1, index + 1)]
            default: break
            }
        }
    }
}

private struct SidebarRow: View {
    let item: SettingsPane
    let selected: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let shade = Preferences.shared.appColor.shade(dark: colorScheme == .dark)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: item.symbol)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(selected ? shade : Theme.accent)
                    .frame(width: 18)
                Text(item.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(selected ? shade : Color.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.09) : (hovering ? Color.primary.opacity(0.05) : .clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SettingsDetail: View {
    let selection: SettingsSelection
    @Bindable var prefs: Preferences
    let engine: FocusEngine
    let coordinator: AppCoordinator

    var body: some View {
        Group {
            switch selection.pane ?? .focus {
            case .focus: FocusPane(prefs: prefs)
            case .alerts: AlertsPane(prefs: prefs, coordinator: coordinator)
            case .wellness: WellnessPane(prefs: prefs, coordinator: coordinator)
            case .breakScreen: BreakScreenPane(prefs: prefs, coordinator: coordinator)
            case .general: GeneralPane(prefs: prefs, coordinator: coordinator)
            case .today: TodayPane(engine: engine, prefs: prefs)
            case .about: AboutPane()
            }
        }
        .formStyle(.grouped)
    }
}

/// A row with the value on the right and a compact stepper.
struct ValueStepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    let format: (Int) -> String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(format(value)).monospacedDigit()
                Stepper("", value: $value, in: range, step: step).labelsHidden()
            }
        }
    }
}

// MARK: - Focus & Breaks

struct FocusPane: View {
    @Bindable var prefs: Preferences

    private func binding<T>(_ keyPath: ReferenceWritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { prefs[keyPath: keyPath] },
                set: { prefs[keyPath: keyPath] = $0; prefs.syncModeWithRhythm() })
    }

    var body: some View {
        Form {
            Section {
                Picker("Mode", selection: Binding(get: { prefs.mode }, set: { prefs.apply($0) })) {
                    ForEach(FocusMode.allCases) { Text($0.title).tag($0) }
                }
                ValueStepperRow(title: "Focus", value: binding(\.focusMinutes), range: 5...180, step: 5) { "\($0) min" }
                Picker("Break", selection: binding(\.shortBreakSeconds)) {
                    ForEach(RhythmTuner.withCurrent(RhythmTuner.breakOptions, prefs.shortBreakSeconds), id: \.self) {
                        Text(TimeFormat.words(TimeInterval($0))).tag($0)
                    }
                }
            } footer: {
                Text(prefs.mode.blurb)
            }

            Section("Long breaks") {
                Toggle("Long breaks", isOn: binding(\.longBreaksEnabled))
                    .tint(Theme.accent)
                if prefs.longBreaksEnabled {
                    ValueStepperRow(title: "After", value: binding(\.longBreakEvery), range: 2...8) { "\($0) sessions" }
                    Picker("Length", selection: binding(\.longBreakMinutes)) {
                        ForEach(RhythmTuner.withCurrent(RhythmTuner.longOptions, prefs.longBreakMinutes), id: \.self) {
                            Text("\($0) min").tag($0)
                        }
                    }
                }
            }

            Section {
                Picker("Skipping", selection: $prefs.skipDifficulty) {
                    ForEach(SkipDifficulty.allCases) { Text($0.title).tag($0) }
                }
                Picker("Snoozes per day", selection: $prefs.snoozesPerDay) {
                    Text("No limit").tag(0)
                    ForEach([1, 2, 3, 5, 10], id: \.self) { Text("\($0)").tag($0) }
                }
                .disabled(prefs.skipDifficulty == .hardcore)
                Toggle("End a break early when it's nearly done", isOn: $prefs.allowEndEarly)
                    .tint(Theme.accent)
                Toggle("Wait for me after each break", isOn: $prefs.waitAfterBreak)
                    .tint(Theme.accent)
            } header: {
                Text("Enforcement")
            } footer: {
                Text(prefs.skipDifficulty.detail + ".")
            }

            Section {
                Picker("Reset the timer after", selection: $prefs.idleResetMinutes) {
                    ForEach([2, 3, 5, 10, 15], id: \.self) { Text("\($0) min away").tag($0) }
                }
            } footer: {
                Text("Time away from your Mac counts as a break, so the focus timer starts over.")
            }
        }
    }
}

// MARK: - Alerts

struct AlertsPane: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator

    var body: some View {
        Form {
            Section("Before a break") {
                Toggle("Show a heads-up card", isOn: $prefs.headsUpEnabled)
                    .tint(Theme.accent)
                Picker("Show it", selection: $prefs.headsUpLeadSeconds) {
                    ForEach([30, 60, 120, 300], id: \.self) { Text("\(TimeFormat.words(TimeInterval($0))) before").tag($0) }
                }
                .disabled(!prefs.headsUpEnabled)
                Picker("Keep it on screen for", selection: $prefs.headsUpVisibleSeconds) {
                    ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) sec").tag($0) }
                }
                .disabled(!prefs.headsUpEnabled)
                LabeledContent("Preview") {
                    Button("Show") { coordinator.previewHeadsUp() }
                }
            }
            Section {
                Toggle("Count down next to the pointer", isOn: $prefs.countdownEnabled)
                    .tint(Theme.accent)
                Picker("Start counting", selection: $prefs.countdownSeconds) {
                    ForEach([5, 10, 15], id: \.self) { Text("\($0) sec before").tag($0) }
                }
                .disabled(!prefs.countdownEnabled)
            } header: {
                Text("Countdown")
            }
        }
    }
}

// MARK: - Wellness

struct WellnessPane: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator

    var body: some View {
        Form {
            Section("Posture") {
                Toggle("Remind me to sit tall", isOn: $prefs.postureEnabled)
                    .tint(Theme.accent)
                Picker("Every", selection: $prefs.postureMinutes) {
                    ForEach(RhythmTuner.withCurrent([10, 15, 20, 30, 45, 60], prefs.postureMinutes), id: \.self) { Text("\($0) min").tag($0) }
                }
                .disabled(!prefs.postureEnabled)
                LabeledContent("Preview") {
                    Button("Show") { coordinator.previewWellness(.posture) }
                }
            }
            Section("Blink") {
                Toggle("Remind me to blink", isOn: $prefs.blinkEnabled)
                    .tint(Theme.accent)
                Picker("Every", selection: $prefs.blinkMinutes) {
                    ForEach(RhythmTuner.withCurrent([5, 10, 15, 20, 30], prefs.blinkMinutes), id: \.self) { Text("\($0) min").tag($0) }
                }
                .disabled(!prefs.blinkEnabled)
                LabeledContent("Preview") {
                    Button("Show") { coordinator.previewWellness(.blink) }
                }
            }
            Section("Appearance") {
                Picker("Size", selection: $prefs.reminderSize) {
                    ForEach(ReminderSize.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("Position") {
                    PositionGrid(selection: $prefs.reminderPosition)
                }
            }
        }
    }
}

/// Nine dots standing for the nine screen positions.
struct PositionGrid: View {
    @Binding var selection: Int

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { col in
                        let index = row * 3 + col
                        Button {
                            selection = index
                        } label: {
                            Circle()
                                .fill(index == selection ? Theme.accent : Color.secondary.opacity(0.35))
                                .frame(width: 9, height: 9)
                                .frame(width: 18, height: 14)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Position \(index + 1)")
                    }
                }
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
    }
}

// MARK: - Break Screen

struct BreakScreenPane: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator
    @State private var allowed = DesktopSnapshotter.isAllowed
    /// The user asked for Blurred desktop before granting permission.
    @State private var wantsDesktop = false

    var body: some View {
        Form {
            Section {
                BackgroundTiles(selection: allowed ? prefs.breakBackground : prefs.effectiveBreakBackground,
                                desktopAllowed: allowed) { choice in
                    if choice == .desktop && !allowed {
                        // Needs Screen Recording first; the choice applies once it's granted.
                        if !DesktopSnapshotter.requestAccess() { DesktopSnapshotter.openPrivacySettings() }
                        wantsDesktop = true
                    } else {
                        prefs.breakBackground = choice
                        wantsDesktop = false
                    }
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                LabeledContent("Screen Recording") {
                    if allowed {
                        Text("Allowed").foregroundStyle(.secondary)
                    } else {
                        Button("Allow…") {
                            if !DesktopSnapshotter.requestAccess() { DesktopSnapshotter.openPrivacySettings() }
                            wantsDesktop = true
                        }
                    }
                }
                LabeledContent("Preview") {
                    Button("Show a break") { coordinator.previewBreak() }
                }
            } footer: {
                Text(allowed
                     ? "Blurred desktop starts each break from a still image of your screen that blurs away. It is never saved."
                     : "Allow Screen Recording to use Blurred desktop: each break starts from your own screen melting into a blur.")
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let now = DesktopSnapshotter.isAllowed
                if now && !allowed && wantsDesktop { prefs.breakBackground = .desktop }
                allowed = now
            }
        }
    }
}

/// Live tiles, one per break background, so each can be seen before choosing it. The sky really runs.
struct BackgroundTiles: View {
    let selection: BreakBackground
    let desktopAllowed: Bool
    let choose: (BreakBackground) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: BreakBackground.allCases.count), spacing: 8) {
            ForEach(BreakBackground.allCases) { option in
                Button { choose(option) } label: {
                    VStack(spacing: 5) {
                        tile(option)
                            .frame(height: 104)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selection == option ? Theme.accent : Color.primary.opacity(0.12),
                                                  lineWidth: selection == option ? 2 : 1)
                            )
                        VStack(spacing: 1) {
                            Text(option.shortTitle)
                                .font(.system(size: 12, weight: selection == option ? .semibold : .regular, design: .rounded))
                                .foregroundStyle(selection == option ? Color.primary : Color.secondary)
                            Text(option.detail)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(.tertiary)
                        }
                        .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option == .desktop && !desktopAllowed ? "Needs Screen Recording" : option.title)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func tile(_ option: BreakBackground) -> some View {
        if option == .sky {
            SkyBackground(time: 12, moon: false, followsPointer: false)
        } else {
            // Blurred desktop: a soft stand-in (we never show your real screen here).
            ZStack {
                LinearGradient(colors: [Color(white: 0.55), Color(white: 0.32)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.5)).frame(width: 34, height: 22).offset(x: -10, y: -4)
                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.35)).frame(width: 28, height: 18).offset(x: 14, y: 8)
            }
            .blur(radius: 3)
            .overlay(alignment: .topTrailing) {
                if !desktopAllowed {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(Circle().fill(.black.opacity(0.45)))
                        .padding(4)
                }
            }
        }
    }
}

// MARK: - General

struct GeneralPane: View {
    @Bindable var prefs: Preferences
    let coordinator: AppCoordinator
    @State private var loginEnabled = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $prefs.appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Color") {
                    AppColorPicker(selection: $prefs.appColor)
                }
                Picker("Menu bar shows", selection: $prefs.menuBarStyle) {
                    ForEach(MenuBarTimerStyle.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Open at login", isOn: Binding(get: { loginEnabled }, set: { value in
                    loginError = LoginItem.set(value)
                    loginEnabled = LoginItem.isEnabled
                }))
                .tint(Theme.accent)
            } footer: {
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }
            Section("Sound") {
                Toggle("Play sounds", isOn: $prefs.soundsEnabled)
                    .tint(Theme.accent)
                LabeledContent("Volume") {
                    HStack {
                        Slider(value: $prefs.volume, in: 0...1).frame(maxWidth: 180).tint(Theme.accent)
                        Button { coordinator.sounds.play(.breakEnd) } label: { Image(systemName: "play.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.borderless)
                            .help("Play a sample")
                    }
                }
                .disabled(!prefs.soundsEnabled)
            }
            Section {
                LabeledContent("Welcome tour") {
                    Button("Show") { coordinator.showOnboarding() }
                }
                LabeledContent("Quit Respite") {
                    Button("Quit") { coordinator.quit() }
                }
            }
        }
    }
}

/// Swatches like the macOS accent colour picker.
struct AppColorPicker: View {
    @Binding var selection: AppColor

    var body: some View {
        HStack(spacing: 7) {
            ForEach(AppColor.allCases) { option in
                Button {
                    selection = option
                } label: {
                    Circle()
                        .fill(option.color)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(.black.opacity(0.12)))
                        .overlay {
                            if option == selection {
                                Circle().fill(.white).frame(width: 6, height: 6)
                            }
                        }
                        .padding(2)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(option.title)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }
        }
    }
}

// MARK: - About

struct AboutPane: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    RespiteMark(size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Respite").font(.system(size: 15, weight: .semibold, design: .rounded))
                        Text("A calm focus timer with gentle breaks and posture & blink reminders.")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                LabeledContent("Version", value: "\(version) (\(build))")
            }
            Section {
                LabeledContent("Activity log") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([EventLog.shared.url])
                    }
                }
            } footer: {
                Text("Every focus session, break and reminder is written to a plain log on your Mac. Nothing leaves your computer.")
            }
            Section("Acknowledgements") {
                LabeledContent("LookAway") {
                    Link("lookaway.com", destination: URL(string: "https://lookaway.com")!)
                        .foregroundStyle(Theme.accent)
                }
                Text("The main inspiration for Respite: its gentle breaks, heads-up reminders and calm feel.")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
                LabeledContent("Craft Anything", value: "Built with it")
                Text("The main tool used to study, plan and build Respite.")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
                LabeledContent("TomatoBar") {
                    Link("github.com/ivoronin/TomatoBar",
                         destination: URL(string: "https://github.com/ivoronin/TomatoBar")!)
                        .foregroundStyle(Theme.accent)
                }
                Text("The menu bar popover, event log, URL commands and \"wait after break\" were inspired by TomatoBar (MIT licence).")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Today

struct TodayPane: View {
    let engine: FocusEngine
    let prefs: Preferences

    var body: some View {
        let t = engine.today
        Form {
            Section {
                LabeledContent("Day score", value: "\(t.score(targetStretch: prefs.focusDuration)) / 100")
            } footer: {
                Text("Up to 60 points for keeping focus stretches close to your plan, 40 for taking your breaks.")
            }
            Section {
                LabeledContent("Focused", value: TimeFormat.compact(t.focusSeconds))
                LabeledContent("Sessions finished", value: "\(t.sessions)")
                LabeledContent("Breaks taken", value: "\(t.breaksTaken)")
                LabeledContent("Breaks skipped", value: "\(t.breaksSkipped)")
                LabeledContent("Longest stretch", value: TimeFormat.compact(max(t.longestStretch, engine.focusElapsed)))
                LabeledContent("Snoozes used", value: "\(t.snoozes)")
            }
        }
    }
}
