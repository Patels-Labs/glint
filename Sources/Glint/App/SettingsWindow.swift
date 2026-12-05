import AppKit
import ServiceManagement
import SwiftUI

/// Preferences: a floating glass sidebar with the selection lens (design system §1b, §7), and the pane beside it.
/// Only settings the app actually acts on are shown.
final class SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsRoot())
            host.sizingOptions = [] // fixed size: don't grow the window by the titlebar's safe area
            let w = NSWindow(contentViewController: host)
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Glint Settings"
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 800, height: 560)) // the content now runs under the titlebar
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window!.makeKeyAndOrderFront(nil)
        window!.orderFrontRegardless()
    }
}

private let ink = Color(nsColor: Ink.adaptive)

private enum Pane: String, CaseIterable, Identifiable {
    case general = "General", shortcuts = "Shortcuts", popup = "Popup", screenshots = "Screenshots"
    case annotate = "Annotate", advanced = "Advanced", about = "About"
    var id: Self { self }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .popup: "rectangle.stack"
        case .screenshots: "camera"
        case .annotate: "pencil.and.outline"
        case .advanced: "slider.horizontal.3"
        case .about: "info.circle"
        }
    }

    @ViewBuilder var view: some View {
        switch self {
        case .general: GeneralPane()
        case .shortcuts: ShortcutsPane()
        case .popup: QuickAccessPane()
        case .screenshots: ScreenshotsPane()
        case .annotate: AnnotatePane()
        case .advanced: AdvancedPane()
        case .about: AboutPane()
        }
    }
}

private final class SettingsModel: ObservableObject { @Published var pane = Pane.general }

private struct SettingsRoot: View {
    @StateObject private var m = SettingsModel() // @State is a macro the Command Line Tools can't expand
    @Namespace private var lens

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                Text(m.pane.rawValue).font(.system(size: 20, weight: .semibold)).padding(.horizontal, 28).padding(.top, 30)
                m.pane.view
            }
            .id(m.pane)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.spring(duration: 0.25, bounce: 0), value: m.pane) // motion.quick cross-fade
        }
        .frame(width: 800, height: 560)
        .ignoresSafeArea() // the sidebar runs up under the traffic lights
        .tint(ink)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Pane.allCases) { p in
                Button {
                    withAnimation(.spring(duration: 0.12, bounce: 0)) { m.pane = p } // motion.snap
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: p.icon).frame(width: 18).foregroundStyle(m.pane == p ? ink : .secondary)
                        Text(p.rawValue)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .contentShape(Rectangle())
                    .background { if m.pane == p { LensView().matchedGeometryEffect(id: "lens", in: lens) } }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.top, 40) // under the traffic lights
        .padding(8)
        .frame(width: 196)
        .frame(maxHeight: .infinity)
        .modifier(GlassPanel(radius: 18))
        .padding(10)
    }
}

/// The selection lens: brighter clear glass, a hairline, and the glowing ink dot on its leading edge.
private struct LensView: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        shape.fill(Color.primary.opacity(0.09))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
            .overlay(alignment: .leading) { Circle().fill(ink).frame(width: 4, height: 4).shadow(color: ink, radius: 3).padding(.leading, 3) }
    }
}

/// Liquid Glass on macOS 26+, a material with a hairline before that.
private struct GlassPanel: ViewModifier {
    let radius: CGFloat
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *) {
            content.glassEffect(.regular.tint(Color(nsColor: Ink.paper).opacity(0.03)), in: shape)
        } else {
            content.background(.regularMaterial, in: shape).overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        }
    }
}

// MARK: - Panes

private struct GeneralPane: View {
    @AppStorage("playSounds") private var playSounds = true
    @AppStorage("afterPopup") private var afterPopup = true
    @AppStorage("afterCopy") private var afterCopy = false
    @AppStorage("afterSave") private var afterSave = false
    @AppStorage("afterAnnotate") private var afterAnnotate = false
    @AppStorage("afterPin") private var afterPin = false
    @StateObject private var m = GeneralModel() // @State is a macro the Command Line Tools can't expand

    var body: some View {
        Form {
            Section {
                LabeledContent("Export location") {
                    HStack {
                        Text((m.exportPath as NSString).abbreviatingWithTildeInPath).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button("Choose…") { m.chooseFolder() }
                    }
                }
            }
            Section {
                Toggle("Start at login", isOn: Binding(get: { m.startAtLogin }, set: m.setLogin))
                if let e = m.loginError { Text(e).font(.caption).foregroundStyle(.red) }
                Toggle("Play sounds", isOn: $playSounds)
                if Updates.isConfigured {
                    Toggle("Check for updates automatically", isOn: Binding(get: { Updates.automaticallyChecks },
                                                                            set: { Updates.automaticallyChecks = $0 }))
                }
            }
            Section("After capture") {
                Toggle("Show the popup", isOn: $afterPopup)
                Toggle("Copy file to clipboard", isOn: $afterCopy)
                Toggle("Save", isOn: $afterSave)
                Toggle("Open Annotate tool", isOn: $afterAnnotate)
                Toggle("Pin to the screen", isOn: $afterPin)
            }
        }
        .formStyle(.grouped)
    }
}

private final class GeneralModel: ObservableObject {
    @Published var exportPath = Settings.exportDirectory.path
    @Published var startAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?

    func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.directoryURL = Settings.exportDirectory
        p.prompt = "Choose"
        guard p.runModal() == .OK, let url = p.url else { return }
        Settings.exportDirectory = url
        exportPath = url.path
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        startAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private struct ShortcutsPane: View {
    var body: some View {
        Form {
            Section {
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    HStack { Text(action.title); Spacer(); ShortcutField(action: action) }
                }
            } footer: {
                Text("Click a shortcut and type a new one. ⌫ clears it, ⎋ cancels. Use ⌃, ⌥ or ⌘ in every shortcut.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Click to record; hotkeys are paused meanwhile so the current combo doesn't fire a capture. The shortcut shows as
/// keycaps that drop in one by one; while listening, a light runs around the border.
private struct ShortcutField: View {
    let action: HotkeyAction
    @StateObject private var m = RecorderModel()

    var body: some View {
        Button { m.recording ? m.stop() : m.start(action) } label: {
            HStack(spacing: 3) {
                if m.recording {
                    Text("Type shortcut…").foregroundStyle(ink)
                } else if let s = m.current {
                    ForEach(Array(s.keys.enumerated()), id: \.offset) { i, k in
                        Keycap(text: k).transition(.asymmetric(
                            insertion: .offset(y: -8).combined(with: .opacity).animation(.spring(duration: 0.4, bounce: 0.2).delay(Double(i) * 0.05)),
                            removal: .opacity))
                    }
                } else {
                    Text("Record Shortcut").foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 128, minHeight: 28)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay { if m.recording { RunningBorder() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25, bounce: 0), value: m.recording)
        .onAppear { m.current = Settings.shortcut(action) }
        .onDisappear { m.stop() }
    }
}

private struct Keycap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .frame(minWidth: 20, minHeight: 20)
            .padding(.horizontal, text.count > 1 ? 5 : 0)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.15), radius: 0, y: 1)
    }
}

/// An ink light running around the field while it listens. Reduce Motion: a still ink border.
private struct RunningBorder: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if reduceMotion {
            shape.strokeBorder(ink, lineWidth: 1.5)
        } else {
            TimelineView(.animation) { t in
                let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                shape.strokeBorder(AngularGradient(colors: [ink.opacity(0.1), ink, ink.opacity(0.1)], center: .center,
                                                   angle: .degrees(turn * 360)), lineWidth: 1.5)
            }
        }
    }
}

private final class RecorderModel: ObservableObject {
    @Published var current: Shortcut?
    @Published var recording = false
    private var monitor: Any?

    func start(_ action: HotkeyAction) {
        recording = true
        Hotkeys.shared.unregisterAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            switch Int(e.keyCode) {
            case 53: self.stop()                                                    // Esc
            case 51, 117: Settings.setShortcut(nil, for: action); self.current = nil; self.stop()
            default:
                guard let s = Shortcut(event: e) else { NSSound.beep(); return nil }
                Settings.setShortcut(s, for: action); self.current = s; self.stop()
            }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { recording = false; NotificationCenter.default.post(name: .shortcutsChanged, object: nil) }
    }
}

private struct QuickAccessPane: View {
    @AppStorage("popupOnLeft") private var onLeft = false
    @AppStorage("autoClose") private var autoClose = false
    @AppStorage("autoCloseSaves") private var autoCloseSaves = false
    @AppStorage("autoCloseSeconds") private var seconds = 30.0
    @AppStorage("closeAfterDragging") private var closeAfterDragging = true

    var body: some View {
        Form {
            Picker("Position on screen", selection: $onLeft) {
                Text("Left").tag(true)
                Text("Right").tag(false)
            }
            .pickerStyle(.segmented)
            Section("Auto-close") {
                Toggle("Enable", isOn: $autoClose)
                Picker("Action", selection: $autoCloseSaves) {
                    Text("Close").tag(false)
                    Text("Save and Close").tag(true)
                }
                .disabled(!autoClose)
                Picker("Interval", selection: $seconds) {
                    ForEach([5.0, 10, 15, 30, 60, 120], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                }
                .disabled(!autoClose)
            }
            Section {
                Toggle("Close after dragging", isOn: $closeAfterDragging)
            } footer: {
                Text("Hold ⌥ while dragging to do the opposite.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ScreenshotsPane: View {
    @AppStorage("timerSeconds") private var timer = 5
    @AppStorage("showCursor") private var showCursor = false

    var body: some View {
        Form {
            Picker("Self-timer interval", selection: $timer) {
                ForEach([3, 5, 10], id: \.self) { Text("\($0) seconds").tag($0) }
            }
            Toggle("Show cursor on screenshots", isOn: $showCursor)
        }
        .formStyle(.grouped)
    }
}

private struct AnnotatePane: View {
    @AppStorage("smoothDrawing") private var smooth = true
    @AppStorage("drawShadow") private var shadow = true

    var body: some View {
        Form {
            Toggle("Smooth drawing", isOn: $smooth)
            Toggle("Draw shadow on objects", isOn: $shadow)
        }
        .formStyle(.grouped)
    }
}

private struct AdvancedPane: View {
    @AppStorage("pinRounded") private var rounded = true
    @AppStorage("pinShadow") private var shadow = true
    @AppStorage("pinBorder") private var border = true
    @AppStorage("ocrLineBreaks") private var lineBreaks = true
    @AppStorage("keepHistoryDays") private var keepDays = 30

    var body: some View {
        Form {
            Section("Pinned screenshots") {
                Toggle("Rounded corners", isOn: $rounded)
                Toggle("Shadow", isOn: $shadow)
                Toggle("Border", isOn: $border)
            }
            .onChange(of: rounded) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
            .onChange(of: shadow) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
            .onChange(of: border) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
            Section("Text recognition") {
                Toggle("Keep line breaks", isOn: $lineBreaks)
            }
            Section("Capture history") {
                Picker("Keep history", selection: $keepDays) {
                    Text("1 day").tag(1); Text("3 days").tag(3); Text("1 week").tag(7); Text("1 month").tag(30); Text("Forever").tag(0)
                }
                .onChange(of: keepDays) { History.prune() }
                Button("Show History Folder") { NSWorkspace.shared.open(History.dir) }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AboutPane: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: Icon.mark(size: 48) ?? NSImage())
                .foregroundStyle(.primary)
            Text("Glint").font(.title2.bold())
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                .foregroundStyle(.secondary)
            Text("Fast, local-only screenshots for macOS.").font(.callout).foregroundStyle(.secondary)
            Text("© 2026 Heet Patel · GNU GPL v3").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}
