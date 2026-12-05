import AppKit
import QuartzCore

// Glass & Motion building blocks (docs/design-system.md): spring tokens, glass surfaces, and the glint.

/// Spring tokens. One (duration, bounce) pair each, the same numbers SwiftUI and Core Animation take.
enum Motion {
    case snap, quick, hop, glide, smooth, bouncy, push

    var spec: (duration: Double, bounce: Double) {
        switch self {
        case .snap: (0.12, 0)
        case .quick: (0.25, 0)
        case .hop: (0.26, 0.18)  // a small marker skipping between neighbours: quick, with some give
        case .glide: (0.35, 0.1) // a selection moving to its new item
        case .smooth: (0.35, 0.05)
        case .bouncy: (0.4, 0.2)
        case .push: (0.45, 0.1)
        }
    }

    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var omega: Double { 2 * .pi / spec.duration }
    private var zeta: Double { 1 - spec.bounce }

    /// Seconds until the spring is within 0.1% of its target. Reduce Motion: a short fade instead.
    var settle: Double {
        if Motion.reduced { return 0.15 }
        return (zeta >= 0.999 ? 9.23 : 6.91 / zeta) / omega
    }

    /// The spring as a 0→1 curve over `settle`, for window-frame tweens (overshoots past 1 when bouncy).
    func curve(_ p: Double) -> Double {
        if Motion.reduced { return 1 - (1 - p) * (1 - p) }
        let t = p * settle, w = omega, z = zeta
        if z >= 0.999 { return 1 - (1 + w * t) * exp(-w * t) }
        let wd = w * (1 - z * z).squareRoot()
        return 1 - exp(-z * w * t) * (cos(wd * t) + z * w / wd * sin(wd * t))
    }

    /// A layer animation driven by this spring.
    func animation(_ keyPath: String) -> CABasicAnimation {
        if Motion.reduced {
            let a = CABasicAnimation(keyPath: keyPath)
            a.duration = 0.15
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            return a
        }
        let a = CASpringAnimation(perceptualDuration: spec.duration, bounce: spec.bounce)
        a.keyPath = keyPath
        a.duration = a.settlingDuration
        return a
    }
}

/// Glint's accent ("ink"): follows the macOS accent until the user picks one in Settings → General.
/// `light` is ink lifted for glyphs on dark glass; `paper` is a pale tint for glass. Read them when drawing, not once:
/// they follow the setting and the system accent.
enum Ink {
    static let key = "accentColor"
    /// The Mac's own accent hues, minus pink (too close to red beside it).
    static let choices: [(id: String, name: String, color: NSColor)] = [
        ("blue", "Blue", .systemBlue), ("purple", "Purple", .systemPurple), ("red", "Red", .systemRed),
        ("orange", "Orange", .systemOrange), ("yellow", "Yellow", .systemYellow), ("green", "Green", .systemGreen),
        ("graphite", "Graphite", .systemGray),
    ]

    /// The picked choice; until one is picked, the one nearest the Mac's own accent.
    static var current: String {
        let d = UserDefaults.standard
        if let id = d.string(forKey: key), choices.contains(where: { $0.id == id }) { return id }
        switch d.object(forKey: "AppleAccentColor") as? Int { // unset = blue (multicolour)
        case -1: return "graphite"
        case 0, 6: return "red"
        case 1: return "orange"
        case 2: return "yellow"
        case 3: return "green"
        case 5: return "purple"
        default: return "blue"
        }
    }

    static var ink: NSColor {
        let c = choices.first { $0.id == current }!.color
        return c.usingColorSpace(.sRGB) ?? c
    }
    static var light: NSColor { ink.blended(withFraction: 0.3, of: .white) ?? ink }
    static var paper: NSColor { ink.blended(withFraction: 0.88, of: .white) ?? ink }
    /// For glyphs and text that sit on either light or dark backgrounds.
    static let adaptive = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? light : ink }
}

/// The selection lens: a brighter, raised fill with a hairline highlight. No colour, no marker: it reads as the
/// glass under the selected item lifting toward you.
enum Lens {
    static func style(_ l: CALayer, radius: CGFloat) {
        l.backgroundColor = NSColor(white: 1, alpha: 0.16).cgColor
        l.cornerRadius = radius
        l.cornerCurve = .continuous
        l.borderWidth = 0.5
        l.borderColor = NSColor(white: 1, alpha: 0.22).cgColor
    }

    static func clear(_ l: CALayer) {
        l.backgroundColor = nil
        l.borderWidth = 0
    }
}

/// A Liquid Glass surface. Put subviews in `content`, which sits inside the glass.
final class GlassView: NSView {
    enum Style { case regular, clear }
    let content = NSView()
    private let effect: NSGlassEffectView

    var radius: CGFloat {
        didSet { effect.cornerRadius = radius; layer?.cornerRadius = radius }
    }

    init(frame: NSRect, radius: CGFloat, style: Style = .regular, tint: NSColor? = nil) {
        self.radius = radius
        effect = NSGlassEffectView(frame: CGRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        effect.cornerRadius = radius
        effect.style = style == .clear ? .clear : .regular
        effect.tintColor = tint ?? Ink.paper.withAlphaComponent(0.03) // every Glint surface leans faintly toward paper
        effect.contentView = content
        effect.autoresizingMask = [.width, .height]
        addSubview(effect)
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            wantsLayer = true
            layer!.cornerRadius = radius
            layer!.borderWidth = 1
            layer!.borderColor = NSColor.separatorColor.cgColor
        }
    }

    required init?(coder: NSCoder) { fatalError() }
}

extension NSView {
    /// The glint: one band of light sweeps across the view when an action commits (design system §1b).
    /// Reduce Motion: a 200 ms brighten instead.
    func glint(cornerRadius: CGFloat? = nil) {
        let sheen = NSView(frame: bounds)
        sheen.wantsLayer = true
        sheen.layer!.cornerRadius = cornerRadius ?? bounds.height / 2
        sheen.layer!.cornerCurve = .continuous
        sheen.layer!.masksToBounds = true
        addSubview(sheen)
        let duration: Double
        if Motion.reduced {
            sheen.layer!.backgroundColor = NSColor(white: 1, alpha: 0.25).cgColor
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 1
            a.toValue = 0
            duration = 0.2
            a.duration = duration
            sheen.layer!.opacity = 0
            sheen.layer!.add(a, forKey: "glint")
        } else {
            let band = CAGradientLayer()
            band.frame = sheen.bounds
            band.colors = [NSColor(white: 1, alpha: 0).cgColor, NSColor(white: 1, alpha: 0.55).cgColor, NSColor(white: 1, alpha: 0).cgColor]
            band.locations = [0.35, 0.5, 0.65]
            band.startPoint = CGPoint(x: 0, y: 0.38) // ~105°: the band leans slightly
            band.endPoint = CGPoint(x: 1, y: 0.62)
            sheen.layer!.addSublayer(band)
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = -bounds.width * 1.3
            a.toValue = bounds.width * 1.3
            duration = 0.6
            a.duration = duration
            a.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
            band.transform = CATransform3DMakeTranslation(bounds.width * 1.3, 0, 0)
            band.add(a, forKey: "glint")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { sheen.removeFromSuperview() }
    }

    /// Springs the view in from `scale` and a small offset (hover chrome, appearing panels). Visual only: the model
    /// stays at identity, so AppKit's own layout is untouched.
    func springIn(from scale: CGFloat = 0.96, dx: CGFloat = 0, dy: CGFloat = -6, delay: Double = 0, motion: Motion = .bouncy) {
        guard let layer else { return }
        let c = CGPoint(x: bounds.midX, y: bounds.midY) // NSView layers anchor at the corner: scale about the centre
        var t = CATransform3DMakeTranslation(c.x + (Motion.reduced ? 0 : dx), c.y + (Motion.reduced ? 0 : dy), 0)
        t = CATransform3DScale(t, Motion.reduced ? 1 : scale, Motion.reduced ? 1 : scale, 1)
        t = CATransform3DTranslate(t, -c.x, -c.y, 0)
        let a = motion.animation("transform")
        a.fromValue = t
        a.toValue = CATransform3DIdentity
        a.beginTime = CACurrentMediaTime() + delay
        a.fillMode = .backwards
        layer.add(a, forKey: "springIn")
    }

    /// Shrinks the view about its centre and holds there (a leaving panel, just before it's ordered out).
    func springOut(to scale: CGFloat) {
        guard let layer, !Motion.reduced else { return }
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        var t = CATransform3DMakeTranslation(c.x, c.y, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        t = CATransform3DTranslate(t, -c.x, -c.y, 0)
        let a = Motion.quick.animation("transform")
        a.toValue = t
        a.fillMode = .forwards
        a.isRemovedOnCompletion = false
        layer.add(a, forKey: "springOut")
    }
}
