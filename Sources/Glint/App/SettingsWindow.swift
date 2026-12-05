import AppKit
import ImageIO
import ServiceManagement
import SwiftUI

/// Preferences (design system §7): a floating glass sidebar with the selection lens, and the pane in an inset well
/// beside it. Each pane is a stack of cards: the group title sits inside the card and rows are separated by 2pt gaps.
/// Going deeper (Capture History) raises a sheet over the pane, which recedes behind it with its title left showing as
/// a lip: click the lip, press Esc or swipe down with two fingers to go back. Only settings the app acts on are shown.
final class SettingsWindow {
    private static var window: NSWindow?

    /// `pane` and `history` pick where it opens (for `Glint --demo-settings`).
    static func show(pane: String? = nil, history: Bool = false) {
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
            w.setContentSize(SettingsRoot.size) // the content runs under the titlebar
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                SettingsModel.shared.closeHistory() // drops the app-wide event monitors with the sheet
            }
            window = w
        }
        let m = SettingsModel.shared
        if let pane, let p = Pane(rawValue: pane) { m.select(p) }
        if history { m.select(.general); m.openHistory() }
        NSApp.activate(ignoringOtherApps: true)
        window!.makeKeyAndOrderFront(nil)
        window!.orderFrontRegardless()
    }
}

// MARK: - Shell

private let ink = Color(nsColor: Ink.adaptive)
private let rowFill = Color.primary.opacity(0.07)
private let wellFill = Color(nsColor: NSColor(name: nil) {
    $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0, alpha: 0.18) : NSColor(white: 0, alpha: 0.035)
})

private enum Pane: String, CaseIterable, Identifiable {
    case general = "General", shortcuts = "Shortcuts", popup = "Popup", screenshots = "Screenshots"
    case annotate = "Annotate", advanced = "Advanced", about = "About"
    var id: Self { self }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .popup: "rectangle.stack"
        case .screenshots: "camera.viewfinder"
        case .annotate: "pencil.tip.crop.circle"
        case .advanced: "slider.horizontal.3"
        case .about: "info.circle"
        }
    }

    /// The sidebar is three groups: everyday, capture and editing, and the rest.
    var gapBefore: CGFloat { self == .screenshots || self == .advanced ? 14 : 0 }
    static let rowHeight: CGFloat = 34
    var top: CGFloat {
        let i = Pane.allCases.firstIndex(of: self)!
        return Pane.allCases[...i].reduce(0) { $0 + $1.gapBefore } + CGFloat(i) * Pane.rowHeight
    }
}

private final class SettingsModel: ObservableObject {
    static let shared = SettingsModel()
    @Published var pane = Pane.general
    @Published var history = false
    private var swipe: Any?, escape: Any?
    private var pull: CGFloat = 0

    private var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var push: Animation { reduced ? .easeOut(duration: 0.15) : .spring(duration: 0.45, bounce: 0.1) } // motion.push

    func select(_ p: Pane) {
        if history { closeHistory() }
        withAnimation(reduced ? .easeOut(duration: 0.15) : .spring(duration: 0.12, bounce: 0)) { pane = p } // motion.snap
    }

    func openHistory() {
        withAnimation(push) { history = true }
        guard swipe == nil else { return }
        // Esc goes back too (a key monitor: nothing in the pane holds focus, so onExitCommand can't see it).
        escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard e.keyCode == 53, e.window?.title == "Glint Settings", let self else { return e }
            closeHistory()
            return nil
        }
        pull = 0
        // Two fingers moving down (in the fingers' direction, whatever the scroll setting) pull the sheet back down.
        swipe = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            guard let self, e.hasPreciseScrollingDeltas else { return e }
            if e.phase == .began { pull = 0 }
            pull += e.isDirectionInvertedFromDevice ? e.scrollingDeltaY : -e.scrollingDeltaY
            if pull > 90 { closeHistory() }
            if e.phase == .ended || e.phase == .cancelled { pull = 0 }
            return e
        }
    }

    func closeHistory() {
        withAnimation(push) { history = false }
        for m in [swipe, escape].compactMap({ $0 }) { NSEvent.removeMonitor(m) }
        swipe = nil
        escape = nil
    }
}

private struct SettingsRoot: View {
    static let size = CGSize(width: 800, height: 580)
    @ObservedObject private var m = SettingsModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            well
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea() // the sidebar runs up under the traffic lights
        .tint(ink)
    }

    private var sidebar: some View {
        ZStack(alignment: .topLeading) {
            // One lens behind the rows; it slides to the selected row and stretches on the way (stretch.lens).
            LensView()
                .phaseAnimator(reduceMotion ? [1.0] : [1.0, 1.08, 1.0], trigger: m.pane) { v, s in v.scaleEffect(x: 1, y: s) }
                    animation: { _ in .spring(duration: 0.12, bounce: 0) }
                .frame(height: Pane.rowHeight)
                .offset(y: m.pane.top)
            VStack(spacing: 0) {
                ForEach(Pane.allCases) { p in
                    Button { m.select(p) } label: {
                        HStack(spacing: 9) {
                            Image(systemName: p.icon).frame(width: 18).foregroundStyle(m.pane == p ? ink : .secondary)
                            Text(p.rawValue).fontWeight(m.pane == p ? .semibold : .regular)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: Pane.rowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, p.gapBefore)
                }
            }
        }
        .padding(.top, 44) // under the traffic lights
        .padding(8)
        .frame(width: 196)
        .frame(maxHeight: .infinity, alignment: .top)
        .modifier(GlassPanel(radius: 20))
        .padding(10)
    }

    private var well: some View {
        ZStack(alignment: .top) {
            PaneView(pane: m.pane, openHistory: m.openHistory)
                .id(m.pane)
                .transition(.opacity)
                .animation(.spring(duration: 0.25, bounce: 0), value: m.pane) // motion.quick cross-fade
                // depth.recede: the parent sinks back while a sheet is up.
                .scaleEffect(m.history && !reduceMotion ? 0.96 : 1, anchor: .top)
                .brightness(m.history ? -0.3 : 0)
                .blur(radius: m.history && !reduceMotion ? 2 : 0)
                .allowsHitTesting(!m.history)
            if m.history {
                // The lip: the parent's title stays visible above the sheet; clicking it goes back.
                Button(action: m.closeHistory) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .frame(height: 64)
                    .help("Back to General (Esc)")
                HistorySheet()
                    .padding(.top, 64)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(wellFill)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 10))
    }
}

/// The selection lens: brighter clear glass with a top highlight, a soft shadow, and the glowing ink dot on its
/// leading edge.
private struct LensView: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        shape.fill(Color.primary.opacity(0.1))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.35), Color.primary.opacity(0.08)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
            .overlay(alignment: .leading) { Circle().fill(ink).frame(width: 4, height: 4).shadow(color: ink, radius: 3).padding(.leading, 4) }
    }
}

/// Liquid Glass on macOS 26+, a material with a hairline before that.
private struct GlassPanel: ViewModifier {
    let radius: CGFloat
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *), !GlassTier.forceFallback {
            content.glassEffect(.regular.tint(Color(nsColor: Ink.paper).opacity(0.03)), in: shape)
        } else {
            content.background(.regularMaterial, in: shape).overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        }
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

private final class Counter: ObservableObject { @Published var n = 0 }

/// A committing action: an ink capsule that glints when pressed.
private struct GlintButton: View {
    let title: String
    let action: () -> Void
    @StateObject private var c = Counter()

    var body: some View {
        Button { c.n += 1; action() } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(Color(nsColor: Ink.ink)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(GlintSweep(trigger: c.n, radius: 13))
    }
}

// MARK: - Cards and rows

/// A group: its title is the card's first cell, then the rows, then the footer, all 2pt apart.
private struct Card<Rows: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(spacing: 2) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold)).tracking(0.6)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(EdgeInsets(top: 10, leading: 14, bottom: 4, trailing: 14))
                    .background(rowFill)
            }
            rows
            if let footer {
                Text(footer)
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(EdgeInsets(top: 4, leading: 14, bottom: 10, trailing: 14))
                    .background(rowFill)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 42)
        .background(rowFill)
    }
}

private struct SwitchRow: View {
    let label: String
    @Binding var on: Bool
    var body: some View { Row(label: label) { Toggle(label, isOn: $on).toggleStyle(.switch).labelsHidden() } }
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

// MARK: - Panes

private struct PaneView: View {
    let pane: Pane
    let openHistory: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(pane.rawValue).font(.system(size: 26, weight: .bold)).tracking(-0.3).padding(.leading, 2).padding(.bottom, 4)
                switch pane {
                case .general: GeneralPane(openHistory: openHistory)
                case .shortcuts: ShortcutsPane()
                case .popup: QuickAccessPane()
                case .screenshots: ScreenshotsPane()
                case .annotate: AnnotatePane()
                case .advanced: AdvancedPane()
                case .about: AboutPane()
                }
            }
            .padding(EdgeInsets(top: 22, leading: 24, bottom: 24, trailing: 24))
        }
    }
}

private let keepOptions: [(String, Int)] = [("1 day", 1), ("3 days", 3), ("1 week", 7), ("1 month", 30), ("Forever", 0)]

private struct GeneralPane: View {
    let openHistory: () -> Void
    @AppStorage("playSounds") private var playSounds = true
    @AppStorage("afterPopup") private var afterPopup = true
    @AppStorage("afterCopy") private var afterCopy = false
    @AppStorage("afterSave") private var afterSave = false
    @AppStorage("afterAnnotate") private var afterAnnotate = false
    @AppStorage("afterPin") private var afterPin = false
    @AppStorage("keepHistoryDays") private var keepDays = 30
    @StateObject private var m = GeneralModel() // @State is a macro the Command Line Tools can't expand

    var body: some View {
        Card(title: "Startup", footer: m.loginError) {
            SwitchRow(label: "Start at login", on: Binding(get: { m.startAtLogin }, set: m.setLogin))
            SwitchRow(label: "Play sounds", on: $playSounds)
        }
        Card(title: "Saving") {
            Row(label: "Export location", detail: (m.exportPath as NSString).abbreviatingWithTildeInPath) {
                Button("Choose…") { m.chooseFolder() }
            }
        }
        if Updates.isConfigured {
            Card(title: "Updates") {
                SwitchRow(label: "Check automatically", on: Binding(get: { m.autoUpdate }, set: { m.autoUpdate = $0; Updates.automaticallyChecks = $0 }))
                Row(label: "Glint \(m.version)") { GlintButton(title: "Check Now") { Updates.checkNow() } }
            }
        }
        Card(title: "After capture") {
            SwitchRow(label: "Show the popup", on: $afterPopup)
            SwitchRow(label: "Copy file to clipboard", on: $afterCopy)
            SwitchRow(label: "Save", on: $afterSave)
            SwitchRow(label: "Open Annotate tool", on: $afterAnnotate)
            SwitchRow(label: "Pin to the screen", on: $afterPin)
        }
        Card(title: "History", footer: "Captures stay on this Mac.") {
            Button(action: openHistory) {
                Row(label: "Capture History") {
                    Text(keepOptions.first { $0.1 == keepDays }?.0 ?? "\(keepDays) days").foregroundStyle(.secondary)
                    Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary) // it rises
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
        Card(title: "Capture", footer: "Click a shortcut and press new keys. ⌫ clears it, Esc keeps the old one. Every shortcut needs ⌃, ⌥ or ⌘.") {
            ForEach(HotkeyAction.allCases.filter { !Self.tools.contains($0) }, id: \.self) { a in Row(label: a.title) { ShortcutField(action: a) } }
        }
        Card(title: "Tools") {
            ForEach(HotkeyAction.allCases.filter { Self.tools.contains($0) }, id: \.self) { a in Row(label: a.title) { ShortcutField(action: a) } }
        }
    }
}

/// Click to record; hotkeys are paused meanwhile so the current combo doesn't fire a capture. The shortcut shows as
/// keycaps that drop in one by one; while listening, a light runs around the border; a new shortcut glints.
private struct ShortcutField: View {
    let action: HotkeyAction
    @StateObject private var m = RecorderModel()

    var body: some View {
        Button { m.recording ? m.stop() : m.start(action) } label: {
            HStack(spacing: 3) {
                if m.recording {
                    Text("Press keys…").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 6)
                } else if let s = m.current {
                    ForEach(Array(s.keys.enumerated()), id: \.offset) { i, k in
                        Keycap(text: k).transition(.asymmetric(
                            insertion: .offset(y: -10).combined(with: .scale(scale: 0.8)).combined(with: .opacity)
                                .animation(.spring(duration: 0.4, bounce: 0.2).delay(Double(i) * 0.06)),
                            removal: .opacity))
                    }
                } else {
                    Text("Record Shortcut").font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 6)
                }
            }
            .frame(minWidth: 84, minHeight: 28, alignment: .trailing)
            .padding(.horizontal, 3)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
            .overlay { if m.recording { RunningBorder() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(GlintSweep(trigger: m.recorded, radius: 8))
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
            .frame(minWidth: 22, minHeight: 22)
            .padding(.horizontal, text.count > 1 ? 5 : 0)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.18), radius: 0, y: 1)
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

private struct QuickAccessPane: View {
    @AppStorage("popupOnLeft") private var onLeft = false
    @AppStorage("autoClose") private var autoClose = false
    @AppStorage("autoCloseSaves") private var autoCloseSaves = false
    @AppStorage("autoCloseSeconds") private var seconds = 30.0
    @AppStorage("closeAfterDragging") private var closeAfterDragging = true

    var body: some View {
        Card(title: "Position") {
            Row(label: "Position on screen") {
                Picker("Position on screen", selection: $onLeft) { Text("Left").tag(true); Text("Right").tag(false) }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
        }
        Card(title: "Auto-close") {
            SwitchRow(label: "Close popups automatically", on: $autoClose)
            MenuRow(label: "Action", value: $autoCloseSaves, options: [("Close", false), ("Save and Close", true)]).disabled(!autoClose)
            MenuRow(label: "After", value: $seconds, options: [5.0, 10, 15, 30, 60, 120].map { ("\(Int($0)) seconds", $0) }).disabled(!autoClose)
        }
        Card(title: "Dragging", footer: "Hold ⌥ while dragging to do the opposite.") {
            SwitchRow(label: "Close after dragging", on: $closeAfterDragging)
        }
    }
}

private struct ScreenshotsPane: View {
    @AppStorage("timerSeconds") private var timer = 5
    @AppStorage("showCursor") private var showCursor = false

    var body: some View {
        Card(title: "Capture") {
            MenuRow(label: "Self-timer interval", value: $timer, options: [3, 5, 10].map { ("\($0) seconds", $0) })
            SwitchRow(label: "Show cursor on screenshots", on: $showCursor)
        }
    }
}

private struct AnnotatePane: View {
    @AppStorage("smoothDrawing") private var smooth = true
    @AppStorage("drawShadow") private var shadow = true

    var body: some View {
        Card(title: "Drawing") {
            SwitchRow(label: "Smooth drawing", on: $smooth)
            SwitchRow(label: "Draw shadow on objects", on: $shadow)
        }
    }
}

private struct AdvancedPane: View {
    @AppStorage("pinRounded") private var rounded = true
    @AppStorage("pinShadow") private var shadow = true
    @AppStorage("pinBorder") private var border = true
    @AppStorage("ocrLineBreaks") private var lineBreaks = true

    var body: some View {
        Card(title: "Pinned screenshots") {
            SwitchRow(label: "Rounded corners", on: $rounded)
            SwitchRow(label: "Shadow", on: $shadow)
            SwitchRow(label: "Border", on: $border)
        }
        .onChange(of: rounded) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
        .onChange(of: shadow) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
        .onChange(of: border) { PinWindow.all.forEach { $0.pinView.applyStyle() } }
        Card(title: "Text recognition") {
            SwitchRow(label: "Keep line breaks", on: $lineBreaks)
        }
    }
}

private struct AboutPane: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: Icon.mark(size: 56) ?? NSImage()).foregroundStyle(.primary)
            Text("Glint").font(.title2.bold())
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                .foregroundStyle(.secondary)
            Text("Fast, local-only screenshots for macOS.").font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        Card(footer: "© 2026 Heet Patel · GNU GPL v3") {
            Row(label: "Source code") { Link("github.com/Patels-Labs/glint", destination: URL(string: "https://github.com/Patels-Labs/glint")!) }
        }
    }
}

// MARK: - Capture History sheet

private struct HistorySheet: View {
    @AppStorage("keepHistoryDays") private var keepDays = 30
    @StateObject private var t = HistoryThumbs()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Capture History").font(.system(size: 17, weight: .bold))
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.open(History.dir) }
                }
                Card(footer: "History never leaves this Mac. Older captures are removed automatically; the latest 10 are always kept.") {
                    MenuRow(label: "Keep captures for", value: $keepDays, options: keepOptions)
                    Row(label: "Stored at") {
                        Text((History.dir.path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                    }
                }
                .onChange(of: keepDays) { History.prune(); t.load() }
                if !t.items.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(t.items) { item in
                            Button { t.restore(item.url) } label: {
                                Color.clear.frame(height: 76)
                                    .overlay { Image(nsImage: item.image).resizable().aspectRatio(contentMode: .fill) }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                            .help("Open in a popup")
                        }
                    }
                }
            }
            .padding(20)
        }
        .modifier(GlassPanel(radius: 20))
        .shadow(color: .black.opacity(0.3), radius: 20, y: -4)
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
