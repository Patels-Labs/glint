import AppKit
import ImageIO
import NightKit
import ServiceManagement
import SwiftUI

/// Preferences, built from NightKit: its glass Settings window, sidebar of coloured tiles, grouped rows and controls.
enum GlintSettings {
    /// `pane` picks the page it opens on (for `Glint --demo-settings <page>`).
    static func show(pane: String? = nil) {
        if let pane, let p = Pane(rawValue: pane) { SettingsModel.shared.pane = p }
        SettingsWindow.show(title: "Glint Settings") { SettingsRoot() }
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" }) else { return }
        w.orderFrontRegardless() // from the menu bar or the terminal, while another app is active
        watch(w)
    }

    /// Pauses the global shortcuts while Glint is active with the Shortcuts page open, so the recorder gets every key.
    private static var watching = false
    private static func watch(_ w: NSWindow) {
        update(w)
        guard !watching else { return }
        watching = true
        let c = NotificationCenter.default
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            c.addObserver(forName: name, object: nil, queue: .main) { _ in update(w) }
        }
        c.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in update(w, closing: true) }
    }

    static func update(_ w: NSWindow? = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" }), closing: Bool = false) {
        Hotkeys.shared.paused = !closing && NSApp.isActive && w?.isVisible == true && SettingsModel.shared.pane == .shortcuts
    }
}

@Observable
private final class SettingsModel {
    static let shared = SettingsModel()
    var pane = Pane.general {
        didSet {
            if pane == .history { HistoryThumbs.shared.load() }
            GlintSettings.update()
        }
    }
}

private enum Pane: String, SettingsPage {
    case general = "General", shortcuts = "Shortcuts", capture = "Capture", editing = "Editing", history = "History", about = "About"

    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "command"
        case .capture: "camera.viewfinder"
        case .editing: "pencil.tip.crop.circle"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }

    /// Each page's tile colour, like System Settings.
    var tile: Color {
        switch self {
        case .general: Color(nsColor: .systemGray)
        case .shortcuts: Color(nsColor: .systemPink)
        case .capture: MainActor.assumeIsolated { Ink.ink.color } // read in the sidebar's body: redraws with the accent
        case .editing: Color(nsColor: .systemOrange)
        case .history: Color(nsColor: .systemGreen)
        case .about: Color(nsColor: .systemIndigo)
        }
    }
}

private struct SettingsRoot: View {
    @Bindable private var m = SettingsModel.shared

    var body: some View {
        SettingsLayout(selection: $m.pane) { pane in
            VStack(alignment: .leading, spacing: 18) {
                SettingsTitle(pane.title)
                switch pane {
                case .general: GeneralPane()
                case .shortcuts: ShortcutsPane()
                case .capture: CapturePane()
                case .editing: EditingPane()
                case .history: HistoryPane()
                case .about: AboutPane()
                }
            }
            .tint(Ink.ink.color)
        }
    }
}

/// A switch row: the label, and NightKit's switch.
private struct SwitchRow: View {
    let label: String
    @Binding var on: Bool
    var body: some View { SettingsRow(label: label) { NightSwitch(label, isOn: $on) } }
}

/// A value from a short list. NightKit's menu takes string ids; the stored value keeps its own type.
private struct MenuRow<Value: Hashable>: View {
    let label: String
    @Binding var value: Value
    let options: [(String, Value)]

    var body: some View {
        let ids = options.indices.map(String.init)
        SettingsRow(label: label) {
            MenuPicker(label, options: zip(ids, options).map { .init(id: $0, name: $1.0) },
                       chosen: options.firstIndex { $0.1 == value }.map(String.init) ?? "") { id in
                if let i = Int(id) { value = options[i].1 }
            }
        }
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
    @State private var m = GeneralModel()

    var body: some View {
        SettingsGroup(title: "Appearance") {
            SettingsRow(label: "Accent colour") { AccentPicker() }
        }
        SettingsGroup(title: "Startup", foot: m.loginError ?? "") {
            SwitchRow(label: "Start at login", on: Binding(get: { m.startAtLogin }, set: m.setLogin))
            SwitchRow(label: "Play sounds", on: $playSounds)
        }
        SettingsGroup(title: "After capture") {
            SwitchRow(label: "Show the popup", on: $afterPopup)
            SwitchRow(label: "Copy to the clipboard", on: $afterCopy)
            SwitchRow(label: "Save to the export folder", on: $afterSave)
            SwitchRow(label: "Open the editor", on: $afterAnnotate)
            SwitchRow(label: "Pin to the screen", on: $afterPin)
        }
        SettingsGroup(title: "Saving") {
            SettingsRow(label: "Export folder", detail: (m.exportPath as NSString).abbreviatingWithTildeInPath) {
                Button("Choose…") { m.chooseFolder() }.quietButton(small: true)
            }
        }
        .onReceive(SettingsWindow.reopened) { _ in m.startAtLogin = SMAppService.mainApp.status == .enabled }
    }
}

@Observable
private final class GeneralModel {
    var exportPath = Settings.exportDirectory.path
    var startAtLogin = SMAppService.mainApp.status == .enabled
    var loginError: String?
    var autoUpdate = Updates.automaticallyChecks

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
        SettingsGroup(title: "Capture") {
            ForEach(HotkeyAction.allCases.filter { !Self.tools.contains($0) }, id: \.self) { ShortcutField(action: $0) }
        }
        SettingsGroup(title: "Tools", foot: "Click a shortcut and press new keys. ⌫ clears it, Esc keeps the old one. Every shortcut needs ⌃, ⌥ or ⌘. Glint's shortcuts are off while this page is in front.") {
            ForEach(HotkeyAction.allCases.filter { Self.tools.contains($0) }, id: \.self) { ShortcutField(action: $0) }
        }
    }
}

/// NightKit's recorder, saving to Glint's shortcuts. No shortcut shows as a "Record Shortcut" cap to click.
private struct ShortcutField: View {
    let action: HotkeyAction
    @State private var caps: [String] = []

    var body: some View {
        SettingsRow(label: action.title) {
            ShortcutRecorder(caps: caps.isEmpty ? ["Record Shortcut"] : caps, record: { e in
                guard let s = Shortcut(event: e) else { return false }
                Settings.setShortcut(s, for: action)
                caps = s.keys
                return true
            }, clear: {
                Settings.setShortcut(nil, for: action)
                caps = []
                return true
            })
        }
        .onAppear { caps = Settings.shortcut(action)?.keys ?? [] }
    }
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
        SettingsGroup(title: "Screenshots") {
            MenuRow(label: "Self-timer", value: $timer, options: [3, 5, 10].map { ("\($0) seconds", $0) })
            SwitchRow(label: "Show the pointer", on: $showCursor)
            SwitchRow(label: "Keep line breaks in captured text", on: $lineBreaks)
        }
        SettingsGroup(title: "Popup", foot: "Hold ⌥ while dragging a popup to do the opposite.") {
            SettingsRow(label: "Position") {
                ChoiceTrack("Position", options: [.init(id: "left", name: "Left"), .init(id: "right", name: "Right")],
                            chosen: onLeft ? "left" : "right") { onLeft = $0 == "left" }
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
        SettingsGroup(title: "Editor") {
            SwitchRow(label: "Smooth drawing", on: $smooth)
            SwitchRow(label: "Shadow under shapes", on: $shadow)
        }
        SettingsGroup(title: "Pinned screenshots") {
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
    private var t = HistoryThumbs.shared

    var body: some View {
        SettingsGroup(foot: "History never leaves this Mac. The latest 10 captures are always kept.") {
            MenuRow(label: "Keep captures for", value: $keepDays, options: keepOptions)
            SettingsRow(label: "Folder", detail: (History.dir.path as NSString).abbreviatingWithTildeInPath) {
                Button("Show in Finder") { NSWorkspace.shared.open(History.dir) }.quietButton(small: true)
            }
        }
        .onChange(of: keepDays) { History.prune(); t.load() }
        .onReceive(SettingsWindow.reopened) { _ in t.load() } // pages are built once: pick up captures taken since
        if !t.items.isEmpty {
            SettingsGroup(title: "Recent") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(t.items) { item in
                        Button { t.restore(item.url) } label: {
                            Color.clear.frame(height: 68)
                                .overlay { Image(nsImage: item.image).resizable().aspectRatio(contentMode: .fill) }
                                .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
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
    @State private var m = GeneralModel()

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text("Glint").font(.system(size: 20, weight: .semibold))
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                    .foregroundStyle(.secondary)
                Text("Fast, local-only screenshots for macOS.").nightText(.footnote)
            }
        }
        .padding(.horizontal, 4)
        if Updates.isConfigured {
            SettingsGroup(title: "Updates") {
                SwitchRow(label: "Check automatically", on: Binding(get: { m.autoUpdate }, set: { m.autoUpdate = $0; Updates.automaticallyChecks = $0 }))
                SettingsRow(label: "Check for updates") { Button("Check Now") { Updates.checkNow() }.prominentButton(small: true) }
            }
        }
        SettingsGroup(foot: "© 2026 Heet Patel · GNU GPL v3") {
            SettingsRow(label: "Source code") { Link("github.com/Patels-Labs/glint", destination: URL(string: "https://github.com/Patels-Labs/glint")!) }
        }
    }
}

private struct HistoryThumb: Identifiable {
    let url: URL
    let image: NSImage
    var id: URL { url }
}

@Observable
private final class HistoryThumbs {
    static let shared = HistoryThumbs()
    var items: [HistoryThumb] = []

    /// Decodes off the main thread (eight full-size decodes stalled the page change), then swaps in.
    func load() {
        let urls = Array(History.all().prefix(8))
        DispatchQueue.global(qos: .userInitiated).async {
            let items = Self.thumbs(urls)
            DispatchQueue.main.async { self.items = items }
        }
    }

    nonisolated private static func thumbs(_ urls: [URL]) -> [HistoryThumb] {
        urls.compactMap { url in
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
