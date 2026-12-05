import AppKit
import ImageIO
import ServiceManagement
import SwiftUI

/// Preferences: native toolbar tabs, one page each, and the window takes each page's height (no empty space).
/// Pages are short stacks of grouped rows: the group title sits above a single rounded card, and rows inside a card
/// are separated by space only, never lines. Only settings the app acts on are shown.
final class SettingsWindow {
    private static var window: NSWindow?
    private static var tabs: SettingsTabs?

    /// `pane` picks the page it opens on (for `Glint --demo-settings`).
    static func show(pane: String? = nil) {
        if window == nil {
            let t = SettingsTabs()
            t.tabStyle = .toolbar
            t.transitionOptions = [.crossfade, .allowUserInteraction]
            for p in Pane.allCases {
                let host = NSHostingController(rootView: PaneView(pane: p))
                host.sizingOptions = [] // the window is sized by hand to the page's fitting height
                host.title = p.rawValue
                let item = NSTabViewItem(viewController: host)
                item.label = p.rawValue
                item.image = NSImage(systemSymbolName: p.icon, accessibilityDescription: p.rawValue)
                t.addTabViewItem(item)
            }
            let w = NSWindow(contentViewController: t)
            w.styleMask = [.titled, .closable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            tabs = t
            window = w
            t.fit(animated: false)
            w.center()
        }
        if let pane, let i = Pane.allCases.firstIndex(where: { $0.rawValue == pane }) { tabs!.selectedTabViewItemIndex = i }
        NSApp.activate(ignoringOtherApps: true)
        window!.makeKeyAndOrderFront(nil)
        window!.orderFrontRegardless()
    }

    /// Re-fits the window after the current page grows or shrinks (a row shown or hidden).
    static func refit() { tabs?.fit(animated: true) }
}

/// Resizes the window to each page as it's selected, keeping the top edge in place.
private final class SettingsTabs: NSTabViewController {
    static let width: CGFloat = 560

    override func tabView(_ tabView: NSTabView, didSelect item: NSTabViewItem?) {
        super.tabView(tabView, didSelect: item)
        fit(animated: true)
    }

    func fit(animated: Bool) {
        guard let w = view.window, let v = tabView.selectedTabViewItem?.viewController?.view else { return }
        let h = NSHostingView(rootView: PaneView(pane: Pane.allCases[selectedTabViewItemIndex])).fittingSize.height
        let size = w.frameRect(forContentRect: CGRect(x: 0, y: 0, width: Self.width, height: h)).size
        var f = w.frame
        f.origin.y += f.height - size.height
        f.size = size
        w.setFrame(f, display: true, animate: animated && !Motion.reduced)
        v.frame = w.contentView?.bounds ?? v.frame
    }
}

// MARK: - Building blocks

private let ink = Color(nsColor: Ink.adaptive)
private let cardFill = Color.primary.opacity(0.05)

private enum Pane: String, CaseIterable {
    case general = "General", shortcuts = "Shortcuts", capture = "Capture", editing = "Editing", history = "History", about = "About"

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

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch pane {
            case .general: GeneralPane()
            case .shortcuts: ShortcutsPane()
            case .capture: CapturePane()
            case .editing: EditingPane()
            case .history: HistoryPane()
            case .about: AboutPane()
            }
        }
        .padding(20)
        .frame(width: SettingsTabs.width)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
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
        if Updates.isConfigured {
            Card(title: "Updates") {
                SwitchRow(label: "Check for updates automatically", on: Binding(get: { m.autoUpdate }, set: { m.autoUpdate = $0; Updates.automaticallyChecks = $0 }))
                Row(label: "Glint \(m.version)") { Button("Check Now") { Updates.checkNow() }.buttonStyle(.glassProminent) }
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
        .onChange(of: autoClose) { DispatchQueue.main.async { SettingsWindow.refit() } }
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
    @StateObject private var t = HistoryThumbs()

    var body: some View {
        Card(footer: "History never leaves this Mac. The latest 10 captures are always kept.") {
            MenuRow(label: "Keep captures for", value: $keepDays, options: keepOptions)
            Row(label: "Folder", detail: (History.dir.path as NSString).abbreviatingWithTildeInPath) {
                Button("Show in Finder") { NSWorkspace.shared.open(History.dir) }
            }
        }
        .onChange(of: keepDays) { History.prune(); t.load() }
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
    @Published var items: [HistoryThumb] = []
    init() { load() }

    func load() {
        items = History.all().prefix(8).compactMap { url in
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
