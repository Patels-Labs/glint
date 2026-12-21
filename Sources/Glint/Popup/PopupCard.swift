import AppKit
import NightKit
import QuartzCore

/// One popup card: a borderless, non-activating panel (never steals focus from the app you paste into).
/// The card is glass with the screenshot inset in it; hovering springs in a close button, a size chip and an action bar.
final class PopupCard: NSPanel {
    static let size = CGSize(width: 216, height: 152)
    static let margin: CGFloat = 40 // transparent room around the card for its shadow

    private(set) var image: CGImage
    let url: URL
    let cardView: CardView
    var isTucked = false // "Temporarily Hide"
    var isClosing = false // ignore hover/keys once leaving (moving the window re-fires mouseEntered → flicker)
    private var autoCloseTimer: Timer?

    init(image: CGImage, url: URL) {
        self.image = image
        self.url = url
        let s = Self.size, m = Self.margin
        cardView = CardView(frame: NSRect(x: 0, y: 0, width: s.width + 2 * m, height: s.height + 2 * m))
        super.init(contentRect: cardView.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = cardView
        cardView.card = self
        cardView.show(image)
    }

    override var canBecomeKey: Bool { false }

    static func windowFrame(forCard r: CGRect) -> CGRect { r.insetBy(dx: -margin, dy: -margin) }
    var cardFrame: CGRect { frame.insetBy(dx: Self.margin, dy: Self.margin) }

    func replaceImage(_ new: CGImage) {
        image = new
        cardView.show(new)
        if let data = Output.png(new) { try? data.write(to: url) }
    }

    // MARK: auto-close (paused while hovered)

    func startAutoClose() {
        autoCloseTimer?.invalidate()
        guard Settings.autoClose else { return }
        autoCloseTimer = Timer.scheduledTimer(withTimeInterval: Settings.autoCloseSeconds, repeats: false) { [weak self] _ in
            guard let self else { return }
            if Settings.autoCloseSaves { PopupManager.shared.save(self) } else { PopupManager.shared.close(self) }
        }
    }

    func pauseAutoClose() { autoCloseTimer?.invalidate() }
}

// MARK: - Card view

final class CardView: NSView, NSDraggingSource {
    weak var card: PopupCard!
    static let radius: CGFloat = 18, inset: CGFloat = 6 // the image's corners stay concentric: 18 − 6 = 12
    private let shadowLayer = CALayer()
    private let imageView = NSView()
    private let sizeLabel = NSTextField(labelWithString: "")
    private var sizeChip: GlassView!
    private let curtain = NSView()
    private var chrome: [NSView] = [] // springs in, staggered, on hover
    private var tab: GlassView!
    private var downPoint: NSPoint?
    private var dragging = false
    private var popover: NSPopover?
    private var copyButton: CardButton!
    private var saveButton: CardButton!

    var cardRect: CGRect { bounds.insetBy(dx: PopupCard.margin, dy: PopupCard.margin) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let r = cardRect, s = PopupCard.size

        shadowLayer.frame = bounds
        shadowLayer.shadowPath = CGPath(roundedRect: r, cornerWidth: Self.radius, cornerHeight: Self.radius, transform: nil)
        shadowLayer.shadowColor = NSColor.black.cgColor
        shadowLayer.shadowOpacity = 0.35
        shadowLayer.shadowRadius = 18
        shadowLayer.shadowOffset = CGSize(width: 0, height: -10)
        layer!.addSublayer(shadowLayer)

        // Frame: glass, with the screenshot inset inside it.
        addSubview(GlassView(frame: r, radius: Self.radius))
        imageView.frame = r.insetBy(dx: Self.inset, dy: Self.inset)
        imageView.wantsLayer = true
        imageView.layer!.cornerRadius = Self.radius - Self.inset
        imageView.layer!.cornerCurve = .continuous
        imageView.layer!.masksToBounds = true
        imageView.layer!.contentsGravity = .resizeAspectFill
        imageView.layer!.backgroundColor = Self.checkerboard
        addSubview(imageView)

        // Hover chrome: a light scrim over the screenshot, then clear-glass controls on it.
        curtain.frame = r
        curtain.alphaValue = 0
        let img = NSRect(x: Self.inset, y: Self.inset, width: s.width - 2 * Self.inset, height: s.height - 2 * Self.inset)
        let scrim = NSView(frame: img)
        scrim.wantsLayer = true
        scrim.layer!.backgroundColor = NSColor(white: 0, alpha: 0.28).cgColor
        scrim.layer!.cornerRadius = Self.radius - Self.inset
        scrim.layer!.cornerCurve = .continuous
        curtain.addSubview(scrim)

        let close = GlassView(frame: NSRect(x: img.minX + 6, y: img.maxY - 30, width: 24, height: 24), radius: 12, style: .clear)
        close.content.addSubview(CardButton(style: .icon, symbol: "close", frame: close.bounds, tip: "Close (⌘W)") {
            [weak self] in PopupManager.shared.close(self!.card) })
        sizeChip = GlassView(frame: NSRect(x: img.maxX - 86, y: img.maxY - 28, width: 80, height: 20), radius: 10, style: .clear)
        sizeLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        sizeLabel.textColor = .white
        sizeChip.content.addSubview(sizeLabel)

        let bar = GlassView(frame: NSRect(x: img.minX + 6, y: img.minY + 6, width: img.width - 12, height: 36), radius: 18, style: .clear)
        copyButton = CardButton(style: .accent, title: "Copy", frame: NSRect(x: 4, y: 4, width: 54, height: 28)) {
            [weak self] in PopupManager.shared.copy(self!.card) }
        saveButton = CardButton(style: .secondary, title: "Save", frame: NSRect(x: 60, y: 4, width: 46, height: 28)) {
            [weak self] in PopupManager.shared.save(self!.card) }
        bar.content.addSubview(copyButton)
        bar.content.addSubview(saveButton)
        let icons: [(String, String, (PopupCard) -> Void)] = [
            ("pencil", "Annotate (double-click)", { Editor.open(card: $0) }),
            ("pin.fill", "Pin to the Screen", { PopupManager.shared.pin($0) }),
            ("ocr", "Extract Text", { OCR.copyText(from: $0.image) }),
        ]
        for (k, (icon, tip, action)) in icons.enumerated() {
            bar.content.addSubview(CardButton(style: .icon, symbol: icon, frame: NSRect(x: bar.bounds.width - 4 - CGFloat(3 - k) * 28, y: 4, width: 28, height: 28), tip: tip) {
                [weak self] in if let card = self?.card { action(card) } })
        }
        chrome = [close, sizeChip, bar]
        chrome.forEach(curtain.addSubview)
        addSubview(curtain)

        // Tab left peeking above the screen edge while tucked away.
        tab = GlassView(frame: NSRect(x: r.minX, y: r.maxY - 30, width: r.width, height: 30), radius: 15)
        let chevron = NSImageView(frame: NSRect(x: (r.width - 18) / 2, y: 6, width: 18, height: 18))
        chevron.image = Icon.image("chevron.up", size: 18)
        tab.content.addSubview(chevron)
        tab.isHidden = true
        addSubview(tab)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ image: CGImage) {
        imageView.layer!.contents = image
        sizeLabel.stringValue = "\(image.width) × \(image.height)"
        sizeLabel.sizeToFit()
        let w = sizeLabel.frame.width + 16, f = sizeChip.frame
        sizeChip.frame = NSRect(x: f.maxX - w, y: f.minY, width: w, height: f.height)
        sizeLabel.frame.origin = CGPoint(x: 8, y: (f.height - sizeLabel.frame.height) / 2)
    }

    /// Feedback: the pressed button says what happened and the glint runs across it before the card leaves.
    func confirm(save: Bool) {
        curtain.alphaValue = 1
        (save ? saveButton : copyButton).confirm(save ? "Saved" : "Copied")
    }

    func hideCurtain() { fadeCurtain(to: 0) }

    func setTucked(_ tucked: Bool) {
        tab.isHidden = !tucked
        curtain.alphaValue = 0
    }

    // Clicks in the transparent shadow margin fall through to whatever is behind.
    override func hitTest(_ point: NSPoint) -> NSView? {
        cardRect.contains(convert(point, from: superview)) ? super.hitTest(point) : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: hover

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: cardRect, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        guard !card.isClosing else { return }
        PopupManager.shared.hovered = card
        card.pauseAutoClose()
        guard !card.isTucked else { return }
        fadeCurtain(to: 1)
        for (i, v) in chrome.enumerated() { v.springIn(delay: Double(i) * 0.02) }
    }

    override func mouseExited(with event: NSEvent) {
        guard !card.isClosing else { return }
        if PopupManager.shared.hovered === card { PopupManager.shared.hovered = nil }
        card.startAutoClose()
        fadeCurtain(to: 0)
    }

    private func fadeCurtain(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Motion.quick.spec.duration
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            curtain.animator().alphaValue = alpha
        }
    }

    // MARK: click / drag out

    override func mouseDown(with event: NSEvent) { downPoint = convert(event.locationInWindow, from: nil) }

    override func mouseUp(with event: NSEvent) {
        if card.isTucked { PopupManager.shared.untuck(card) }
        else if event.clickCount == 2 { Editor.open(card: card) } // double-click opens the editor; the popup stays
        downPoint = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard !card.isTucked, !dragging, let start = downPoint else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard hypot(p.x - start.x, p.y - start.y) > 4 else { return }
        dragging = true
        let drag = NSDraggingItem(pasteboardWriter: card.url as NSURL)
        let w: CGFloat = 130, h = w * CGFloat(card.image.height) / CGFloat(card.image.width)
        drag.setDraggingFrame(NSRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h),
                              contents: NSImage(cgImage: card.image, size: NSSize(width: w, height: h)))
        beginDraggingSession(with: [drag], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragging = false
        downPoint = nil
        log("drag ended operation=\(operation.rawValue)")
        // ⌥ inverts "close after dragging".
        if operation != [], Settings.closeAfterDragging != NSEvent.modifierFlags.contains(.option) {
            PopupManager.shared.close(card)
        }
    }

    // MARK: swipe toward the screen edge to dismiss

    override func scrollWheel(with event: NSEvent) {
        if !card.isTucked { PopupManager.shared.swipe(event, starting: card) }
    }

    // MARK: context menu

    override func rightMouseDown(with event: NSEvent) {
        guard let card else { return }
        let m = PopupManager.shared
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false // no system-injected "Ask Siri" item
        menu.addItem(ActionItem("Copy") { m.copy(card) })
        menu.addItem(ActionItem("Save") { m.save(card) })
        menu.addItem(ActionItem("Save As…") { m.saveAs(card) })
        menu.addItem(ActionItem("Pin to the Screen") { m.pin(card) })
        menu.addItem(ActionItem("Annotate", key: "e") { Editor.open(card: card) })
        menu.addItem(ActionItem("Extract Text") { OCR.copyText(from: card.image) })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quick Look", key: " ", mods: []) { [weak self] in self?.toggleQuickLook() })
        menu.addItem(ActionItem("Rotate Left") { m.transform(card, rotateLeft: true) })
        menu.addItem(ActionItem("Flip Horizontal") { m.transform(card, rotateLeft: false) })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([card.url]) })
        menu.addItem(ActionItem("Move to Trash") { m.trash(card) })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Temporarily Hide") { m.tuck(card) })
        menu.addItem(ActionItem("Close", key: "w") { m.close(card) })
        menu.addItem(ActionItem("Close All") { m.closeAll() })
        menu.addItem(ActionItem("Save All") { m.saveAll() })
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    // MARK: Quick Look (popover beside the card; Space toggles while hovered)

    func toggleQuickLook() {
        if let p = popover, p.isShown { p.close(); return }
        let screen = card.screen ?? NSScreen.main!
        let scale = screen.backingScaleFactor
        let maxW = min(1370, screen.visibleFrame.width - PopupCard.size.width - 120), maxH = min(782, screen.visibleFrame.height - 80)
        let px = CGSize(width: CGFloat(card.image.width) / scale, height: CGFloat(card.image.height) / scale)
        let k = min(maxW / px.width, maxH / px.height, 1)
        let size = CGSize(width: (px.width * k).rounded(), height: (px.height * k).rounded())

        let content = NSView(frame: NSRect(origin: .zero, size: CGSize(width: size.width + 24, height: size.height + 24)))
        let iv = NSImageView(frame: NSRect(x: 12, y: 12, width: size.width, height: size.height))
        iv.image = NSImage(cgImage: card.image, size: size)
        iv.imageScaling = .scaleProportionallyUpOrDown
        content.addSubview(iv)
        let p = NSPopover()
        content.addSubview(CardButton.glass("close", frame: NSRect(x: 20, y: content.frame.height - 44, width: 26, height: 26), tip: "Close") { p.close() })
        let vc = NSViewController()
        vc.view = content
        p.contentViewController = vc
        p.behavior = .applicationDefined
        p.show(relativeTo: cardRect, of: self, preferredEdge: Settings.popupOnLeft ? .maxX : .minX)
        popover = p
    }

    func closeQuickLook() { popover?.close() }

    private static let checkerboard: CGColor = {
        let img = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor(white: 0.78, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 16, height: 16).fill()
            NSColor(white: 0.62, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 8, height: 8).fill(); NSRect(x: 8, y: 8, width: 8, height: 8).fill()
            return true
        }
        return NSColor(patternImage: img).cgColor
    }()
}

// MARK: - Small helpers

/// Capsule buttons for glass chrome: `.accent` is the ink-tinted primary action, `.secondary` and `.icon` are clear
/// with a hover fill. All work on first click in an inactive app.
final class CardButton: NSButton {
    enum Style { case accent, secondary, icon }

    /// A round glass icon button over an image (close, lock). Dark, so it reads on bright screenshots too.
    static func glass(_ symbol: String, frame: NSRect, tip: String, _ handler: @escaping () -> Void) -> GlassView {
        let g = GlassView(frame: frame, radius: frame.height / 2)
        g.appearance = NSAppearance(named: .darkAqua)
        g.content.addSubview(CardButton(style: .icon, symbol: symbol, frame: g.bounds, tip: tip, handler))
        return g
    }

    private let handler: () -> Void
    private let style: Style

    init(style: Style, symbol: String? = nil, title: String? = nil, frame: NSRect, tip: String? = nil, _ handler: @escaping () -> Void) {
        self.handler = handler
        self.style = style
        super.init(frame: frame)
        isBordered = false
        wantsLayer = true
        layer!.cornerRadius = frame.height / 2
        layer!.cornerCurve = .continuous
        layer!.backgroundColor = restColor
        if style == .accent {
            layer!.borderWidth = 0.5
            layer!.borderColor = NSColor(white: 1, alpha: 0.3).cgColor
        }
        if let symbol {
            image = Icon.image(symbol, size: 15)
            imagePosition = .imageOnly
        }
        if let title { setLabel(title) }
        toolTip = tip
        target = self
        action = #selector(fire)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func fire() { handler() }

    private var restColor: CGColor {
        switch style {
        case .accent: Ink.inkColor.withAlphaComponent(0.9).cgColor
        case .secondary, .icon: NSColor.clear.cgColor
        }
    }

    private func setLabel(_ text: String) {
        attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white])
    }

    // Hover: clear buttons gain a faint fill (motion.snap).
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        if style != .accent {
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
        }
    }
    override func mouseEntered(with event: NSEvent) { fill(NSColor(white: 1, alpha: 0.14).cgColor) }
    override func mouseExited(with event: NSEvent) { fill(restColor) }

    private func fill(_ color: CGColor) {
        let a = Motion.snap.layerAnimation("backgroundColor")
        a.fromValue = layer!.presentation()?.backgroundColor ?? layer!.backgroundColor
        layer!.backgroundColor = color
        layer!.add(a, forKey: "fill")
    }

    /// Dim immediately while the mouse is down so the click visibly lands (super runs the tracking loop until mouse-up).
    override func mouseDown(with event: NSEvent) {
        alphaValue = 0.55
        super.mouseDown(with: event)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    /// The action committed: say so in the label and let the glint run across the button.
    func confirm(_ text: String) {
        setLabel(text)
        alphaValue = 1
        glint()
    }
}

final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", mods: NSEvent.ModifierFlags = .command, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = mods
        target = self
    }

    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}
