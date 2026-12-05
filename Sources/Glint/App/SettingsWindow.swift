import AppKit
import ImageIO
import ServiceManagement
import SwiftUI

/// Preferences: one fixed-size sheet of glass. A full-height sidebar (coloured icon tiles, a selection that glides
/// between rows) on the clear glass, and the page beside it on frostier glass. Pages are short stacks of grouped rows:
/// the group title sits above a single rounded card, and rows inside a card are separated by space only, never lines.
final class SettingsWindow {
    static let size = CGSize(width: 780, height: 580)
    private static var window: NSWindow?

    /// `pane` picks the page it opens on (for `Glint --demo-settings`).
    static func show(pane: String? = nil) {
        if window == nil {
            let w = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Glint Settings"
            w.isReleasedWhenClosed = false
            w.isMovableByWindowBackground = true
            // The whole window is one sheet of glass; the sidebar is a brighter panel floating on it.
            w.isOpaque = false
            w.backgroundColor = .clear
            let glass = NSGlassEffectView(frame: CGRect(origin: .zero, size: size))
            glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.4) // frosted enough to read over anything
            let host = NSHostingView(rootView: SettingsRoot())
            host.sizingOptions = []
            host.frame = glass.bounds
            host.autoresizingMask = [.width, .height]
            glass.contentView = host
            w.contentView = glass
            for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didResizeNotification] {
                NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { _ in placeTrafficLights(w) }
            }
            window = w
            w.center()
            HistoryThumbs.shared.load() // ready before the History page is first opened
        }
        if let pane, let p = Pane(rawValue: pane) { SettingsModel.shared.select(p) }
        NSApp.activate(ignoringOtherApps: true)
        window!.makeKeyAndOrderFront(nil)
        window!.orderFrontRegardless()
        placeTrafficLights(window!)
    }

    /// Lowers the close/minimise/zoom buttons into the sidebar's head, where a macOS 27 sidebar window keeps them.
    private static func placeTrafficLights(_ w: NSWindow) {
        guard let close = w.standardWindowButton(.closeButton), let bar = close.superview else { return }
        for (i, k) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let b = w.standardWindowButton(k) else { continue }
            b.setFrameOrigin(CGPoint(x: 18 + CGFloat(i) * 20, y: bar.bounds.height - 22 - b.frame.height / 2))
        }
    }
}

private struct SettingsRoot: View {
    var body: some View {
        HStack(spacing: 0) {
            // macOS 27's sidebar: full height against the window edge, the clearest glass in the window; the page
            // beside it is frosted further so it reads as the solid part.
            Sidebar()
                .frame(width: Sidebar.width)
            Detail()
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
        }
        .ignoresSafeArea()
    }
}

/// The page area. Every page is built once and kept: switching only fades one out and the next in (the new one
/// rising a few points), so a click lands at once however fast pages are flipped. No blur: blurring a whole page
/// every frame halved the frame rate.
private struct Detail: View {
    @ObservedObject private var m = SettingsModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Pane.allCases, id: \.self) { p in
                let on = p == m.pane
                ScrollView { PaneView(pane: p) }
                    .scrollIndicators(.automatic)
                    .opacity(on ? 1 : 0)
                    .offset(y: on || reduceMotion ? 0 : 8)
                    .allowsHitTesting(on)
                    .accessibilityHidden(!on)
                    .animation(on ? .easeOut(duration: 0.18) : .easeOut(duration: 0.06), value: on) // the old page is gone almost at once; the new one eases in
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }
}

private final class SettingsModel: ObservableObject {
    static let shared = SettingsModel()
    @Published var pane = Pane.general

    func select(_ p: Pane) {
        guard p != pane else { return }
        withAnimation(Motion.reduced ? .easeOut(duration: 0.15) : .spring(duration: 0.22, bounce: 0)) { pane = p } // quick: the highlight must keep up with fast clicking
        if p == .history { HistoryThumbs.shared.load() }
    }
}

/// Coloured icon tiles; one selection shape glides to the chosen row.
private struct Sidebar: View {
    static let width: CGFloat = 200
    static let rowHeight: CGFloat = 32
    static let top: CGFloat = 46 // under the traffic lights
    @ObservedObject private var m = SettingsModel.shared
    @ObservedObject private var accent = AccentModel.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.1))
                .frame(height: Self.rowHeight)
                .offset(y: CGFloat(Pane.allCases.firstIndex(of: m.pane)!) * Self.rowHeight)
            VStack(spacing: 0) {
                ForEach(Pane.allCases, id: \.self) { p in
                    row(p)
                        // Selects on mouse down, as native sidebars do, rather than waiting for the click to finish.
                        .gesture(DragGesture(minimumDistance: 0).onChanged { _ in m.select(p) })
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(m.pane == p ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { m.select(p) }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, Self.top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func row(_ p: Pane) -> some View {
        HStack(spacing: 9) {
            Image(systemName: p.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.tile.gradient))
            Text(p.rawValue).font(.system(size: 13, weight: m.pane == p ? .semibold : .regular))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(height: Self.rowHeight)
        .contentShape(Rectangle())
    }
}

// MARK: - Building blocks

private var ink: Color { Color(nsColor: Ink.ink) } // a fresh colour each read: SwiftUI caches a dynamic NSColor
private let cardFill = Color.primary.opacity(0.05)

private enum Pane: String, CaseIterable {
    case general = "General", shortcuts = "Shortcuts", capture = "Capture", editing = "Editing", history = "History", about = "About"

    /// Each page's tile colour, like System Settings.
    var tile: Color {
        switch self {
        case .general: Color(nsColor: .systemGray)
        case .shortcuts: Color(nsColor: .systemPink)
        case .capture: Color(nsColor: Ink.ink)
        case .editing: Color(nsColor: .systemOrange)
        case .history: Color(nsColor: .systemGreen)
        case .about: Color(nsColor: .systemIndigo)
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "command"
        case .capture: "camera.viewfinder"
        case .editing: "pencil.tip.crop.circle"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }
}

/// A group: its title above, one card holding the rows (no dividers), and an optional footnote below.
private struct Card<Rows: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 12)
            }
            VStack(spacing: 0) { rows }
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(cardFill))
            if let footer {
                Text(footer).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            }
        }
    }
}

private struct Row<Trailing: View>: View {
    let label: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12)
        .frame(minHeight: detail == nil ? 34 : 42)
    }
}

private struct SwitchRow: View {
    let label: String
    @Binding var on: Bool
    var body: some View { Row(label: label) { Toggle(label, isOn: $on).toggleStyle(.switch).controlSize(.small).labelsHidden() } }
}

/// A value chosen from a short list: a compact menu on the right of the row.
private struct MenuRow<Value: Hashable>: View {
    let label: String
    @Binding var value: Value
    let options: [(String, Value)]
    var body: some View {
        Row(label: label) {
            Picker(label, selection: $value) { ForEach(options, id: \.1) { Text($0.0).tag($0.1) } }
                .labelsHidden().pickerStyle(.menu).fixedSize()
        }
    }
}

private struct PaneView: View {
    let pane: Pane
    @ObservedObject private var accent = AccentModel.shared // redraws the page in a newly picked accent

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // The page title sits in the title-bar row, level with the traffic lights.
            Text(pane.rawValue).font(.system(size: 15, weight: .semibold))
                .frame(height: 32, alignment: .center)
                .padding(.top, -2)
                .padding(.bottom, -6)
            switch pane {
            case .general: GeneralPane()
            case .shortcuts: ShortcutsPane()
            case .capture: CapturePane()
            case .editing: EditingPane()
            case .history: HistoryPane()
            case .about: AboutPane()
            }
        }
        .padding(EdgeInsets(top: 10, leading: 20, bottom: 20, trailing: 20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(ink)
    }
}

// MARK: - Pages

private struct GeneralPane: View {
    @AppStorage("playSounds") private var playSounds = true
    @AppStorage("afterPopup") private var afterPopup = true
    @AppStorage("afterCopy") private var afterCopy = false
    @AppStorage("afterSave") private var afterSave = false
    @AppStorage("afterAnnotate") private var afterAnnotate = false
    @AppStorage("afterPin") private var afterPin = false
    @StateObject private var m = GeneralModel() // @State is a macro the Command Line Tools can't expand

    var body: some View {
        Card(title: "Appearance") {
            Row(label: "Accent colour") { AccentPicker() }
        }
        Card(title: "Startup", footer: m.loginError) {
            SwitchRow(label: "Start at login", on: Binding(get: { m.startAtLogin }, set: m.setLogin))
            SwitchRow(label: "Play sounds", on: $playSounds)
        }
        Card(title: "After capture") {
            SwitchRow(label: "Show the popup", on: $afterPopup)
            SwitchRow(label: "Copy to the clipboard", on: $afterCopy)
            SwitchRow(label: "Save to the export folder", on: $afterSave)
            SwitchRow(label: "Open the editor", on: $afterAnnotate)
            SwitchRow(label: "Pin to the screen", on: $afterPin)
        }
        Card(title: "Saving") {
            Row(label: "Export folder", detail: (m.exportPath as NSString).abbreviatingWithTildeInPath) {
                Button("Choose…") { m.chooseFolder() }
            }
        }
    }
}

/// The accent swatches. Backed by an ObservableObject rather than @AppStorage, which stopped redrawing after a change.
private final class AccentModel: ObservableObject {
    static let shared = AccentModel()
    @Published var id = Ink.current { didSet { UserDefaults.standard.set(id, forKey: Ink.key) } }
}

private struct AccentPicker: View {
    @ObservedObject private var m = AccentModel.shared

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Ink.choices, id: \.id) { c in
                Button { withAnimation(.spring(duration: 0.26, bounce: 0.18)) { m.id = c.id } } label: {
                    Circle().fill(Color(nsColor: c.color))
                        .overlay { if m.id == c.id { Circle().fill(.white).frame(width: 6, height: 6) } }
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                        .padding(3)
                        .overlay { if m.id == c.id { Circle().strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.5) } }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(c.name)
            }
        }
    }
}

private final class GeneralModel: ObservableObject {
    @Published var exportPath = Settings.exportDirectory.path
    @Published var startAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    @Published var autoUpdate = Updates.automaticallyChecks
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"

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
    private static let tools: Set<HotkeyAction> = [.captureText, .restoreLast, .history]

    var body: some View {
        Card(title: "Capture") {
            ForEach(HotkeyAction.allCases.filter { !Self.tools.contains($0) }, id: \.self) { a in Row(label: a.title) { ShortcutField(action: a) } }
        }
        Card(title: "Tools", footer: "Click a shortcut and press new keys. ⌫ clears it, Esc keeps the old one. Every shortcut needs ⌃, ⌥ or ⌘.") {
            ForEach(HotkeyAction.allCases.filter { Self.tools.contains($0) }, id: \.self) { a in Row(label: a.title) { ShortcutField(action: a) } }
        }
    }
}

/// Click to record; hotkeys are paused meanwhile so the current combo doesn't fire a capture. The shortcut shows as
/// bare keycaps (no box around them) that drop in one by one; while listening, a light runs around the field.
private struct ShortcutField: View {
    let action: HotkeyAction
    @StateObject private var m = RecorderModel()
    @ObservedObject private var settings = SettingsModel.shared // pages stay alive: stop listening when one is left

    var body: some View {
        Button { m.recording ? m.stop() : m.start(action) } label: {
            HStack(spacing: 3) {
                if m.recording {
                    Text("Press keys…").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 10)
                        .frame(height: 24)
                        .overlay { RunningBorder() }
                } else if let s = m.current {
                    ForEach(Array(s.keys.enumerated()), id: \.offset) { i, k in
                        Keycap(text: k).transition(.asymmetric(
                            insertion: .offset(y: -10).combined(with: .scale(scale: 0.8)).combined(with: .opacity)
                                .animation(.spring(duration: 0.4, bounce: 0.2).delay(Double(i) * 0.06)),
                            removal: .opacity))
                    }
                } else {
                    Text("Record Shortcut").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
            }
            .frame(minHeight: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(GlintSweep(trigger: m.recorded, radius: 6))
        .animation(.spring(duration: 0.25, bounce: 0), value: m.recording)
        .help("Click to record a new shortcut")
        .onAppear { m.current = Settings.shortcut(action) }
        .onDisappear { m.stop() }
        .onChange(of: settings.pane) { m.stop() }
    }
}

private struct Keycap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .frame(minWidth: 22, minHeight: 22)
            .padding(.horizontal, text.count > 1 ? 5 : 0)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.09)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
    }
}

/// An ink light running around the field while it listens. Reduce Motion: a still ink border.
private struct RunningBorder: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let shape = Capsule()
        if reduceMotion {
            shape.strokeBorder(ink, lineWidth: 1.5)
        } else {
            TimelineView(.animation) { t in
                let turn = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2
                shape.strokeBorder(AngularGradient(stops: [.init(color: ink.opacity(0), location: 0.6), .init(color: ink, location: 0.85),
                                                           .init(color: ink.opacity(0), location: 1)],
                                                   center: .center, angle: .degrees(turn * 360)), lineWidth: 1.5)
            }
        }
    }
}

private final class RecorderModel: ObservableObject {
    @Published var current: Shortcut?
    @Published var recording = false
    @Published var recorded = 0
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
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.recorded += 1 } // glint once the keys land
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

/// The glint (§1b): a band of light sweeps across when `trigger` changes. Reduce Motion: a 200 ms brighten.
private struct GlintSweep: ViewModifier {
    let trigger: Int
    let radius: CGFloat
    @StateObject private var g = GlintState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    if reduceMotion {
                        Color.white.opacity(g.on ? 0.25 : 0)
                    } else {
                        LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .white.opacity(0.55), location: 0.5),
                                               .init(color: .clear, location: 0.65)],
                                       startPoint: UnitPoint(x: 0, y: 0.38), endPoint: UnitPoint(x: 1, y: 0.62))
                            .offset(x: g.x * geo.size.width * 1.3)
                            .opacity(g.on ? 1 : 0)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .allowsHitTesting(false)
            }
            .onChange(of: trigger) {
                g.x = -1
                g.on = true
                DispatchQueue.main.async {
                    if reduceMotion { withAnimation(.easeOut(duration: 0.2)) { g.on = false }; return }
                    withAnimation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.6)) { g.x = 1 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { g.on = false }
                }
            }
    }
}

private final class GlintState: ObservableObject {
    @Published var x: CGFloat = -1
    @Published var on = false
}


private struct CapturePane: View {
    @AppStorage("popupOnLeft") private var onLeft = false
    @AppStorage("autoClose") private var autoClose = false
    @AppStorage("autoCloseSaves") private var autoCloseSaves = false
    @AppStorage("autoCloseSeconds") private var seconds = 30.0
    @AppStorage("closeAfterDragging") private var closeAfterDragging = true
    @AppStorage("timerSeconds") private var timer = 5
    @AppStorage("showCursor") private var showCursor = false
    @AppStorage("ocrLineBreaks") private var lineBreaks = true

    var body: some View {
        Card(title: "Screenshots") {
            MenuRow(label: "Self-timer", value: $timer, options: [3, 5, 10].map { ("\($0) seconds", $0) })
            SwitchRow(label: "Show the pointer", on: $showCursor)
            SwitchRow(label: "Keep line breaks in captured text", on: $lineBreaks)
        }
        Card(title: "Popup", footer: "Hold ⌥ while dragging a popup to do the opposite.") {
            Row(label: "Position") {
                Picker("Position", selection: $onLeft) { Text("Left").tag(true); Text("Right").tag(false) }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            SwitchRow(label: "Close after dragging", on: $closeAfterDragging)
            SwitchRow(label: "Close automatically", on: $autoClose)
            if autoClose {
                MenuRow(label: "After", value: $seconds, options: [5.0, 10, 15, 30, 60, 120].map { ("\(Int($0)) seconds", $0) })
                MenuRow(label: "Then", value: $autoCloseSaves, options: [("Close", false), ("Save and close", true)])
            }
        }
    }
}

private struct EditingPane: View {
    @AppStorage("smoothDrawing") private var smooth = true
    @AppStorage("drawShadow") private var shadow = true
    @AppStorage("pinRounded") private var rounded = true
    @AppStorage("pinShadow") private var pinShadow = true
    @AppStorage("pinBorder") private var border = true

    var body: some View {
        Card(title: "Editor") {
            SwitchRow(label: "Smooth drawing", on: $smooth)
            SwitchRow(label: "Shadow under shapes", on: $shadow)
        }
        Card(title: "Pinned screenshots") {
            SwitchRow(label: "Rounded corners", on: $rounded)
            SwitchRow(label: "Shadow", on: $pinShadow)
            SwitchRow(label: "Border", on: $border)
        }
        .onChange(of: rounded) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
        .onChange(of: pinShadow) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
        .onChange(of: border) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
    }
}

private let keepOptions: [(String, Int)] = [("1 day", 1), ("3 days", 3), ("1 week", 7), ("1 month", 30), ("Forever", 0)]

private struct HistoryPane: View {
    @AppStorage("keepHistoryDays") private var keepDays = 30
    @ObservedObject private var t = HistoryThumbs.shared

    var body: some View {
        Card(footer: "History never leaves this Mac. The latest 10 captures are always kept.") {
            MenuRow(label: "Keep captures for", value: $keepDays, options: keepOptions)
            Row(label: "Folder", detail: (History.dir.path as NSString).abbreviatingWithTildeInPath) {
                Button("Show in Finder") { NSWorkspace.shared.open(History.dir) }
            }
        }
        .onChange(of: keepDays) { History.prune(); t.load() }
        .onAppear { t.load() }
        if !t.items.isEmpty {
            Card(title: "Recent") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(t.items) { item in
                        Button { t.restore(item.url) } label: {
                            Color.clear.frame(height: 68)
                                .overlay { Image(nsImage: item.image).resizable().aspectRatio(contentMode: .fill) }
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help("Open in a popup")
                    }
                }
                .padding(8)
            }
        }
    }
}

private struct AboutPane: View {
    @StateObject private var m = GeneralModel()

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text("Glint").font(.system(size: 20, weight: .semibold))
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                    .foregroundStyle(.secondary)
                Text("Fast, local-only screenshots for macOS.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        if Updates.isConfigured {
            Card(title: "Updates") {
                SwitchRow(label: "Check automatically", on: Binding(get: { m.autoUpdate }, set: { m.autoUpdate = $0; Updates.automaticallyChecks = $0 }))
                Row(label: "Check for updates") { Button("Check Now") { Updates.checkNow() }.buttonStyle(.glassProminent) }
            }
        }
        Card(footer: "© 2026 Heet Patel · GNU GPL v3") {
            Row(label: "Source code") { Link("github.com/Patels-Labs/glint", destination: URL(string: "https://github.com/Patels-Labs/glint")!) }
        }
    }
}

private struct HistoryThumb: Identifiable {
    let url: URL
    let image: NSImage
    var id: URL { url }
}

private final class HistoryThumbs: ObservableObject {
    static let shared = HistoryThumbs()
    @Published var items: [HistoryThumb] = []

    /// Decodes off the main thread (eight full-size decodes stalled the page change), then swaps in.
    func load() {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let items = thumbs()
            DispatchQueue.main.async { self.items = items }
        }
    }

    private func thumbs() -> [HistoryThumb] {
        History.all().prefix(8).compactMap { url in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let t = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                       kCGImageSourceThumbnailMaxPixelSize: 360] as CFDictionary) else { return nil }
            return HistoryThumb(url: url, image: NSImage(cgImage: t, size: .zero))
        }
    }

    func restore(_ url: URL) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return NSSound.beep() }
        PopupManager.shared.show(img, url: url)
    }
}
