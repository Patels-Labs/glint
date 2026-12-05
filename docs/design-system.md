# Glass & Motion: a design system for macOS apps

A shared design language for native Mac apps on **macOS 26 and later**, built on Liquid Glass. It is app-agnostic: the tokens and patterns below apply to any menu bar utility, settings window, editor or floating panel. Each app adds only its own accent colour and icon.

There is no pre-glass tier. Earlier versions of this document kept a macOS 14–25 fallback; maintaining two looks left both half-finished, so it was dropped. An app that adopts this system requires macOS 26.

Each value carries a source tag:

- **M**: measured from 60 fps screen recordings of well-made Liquid Glass apps.
- **A**: the platform default, from the API.
- **P**: proposed here and tuned by eye.

---

## 1. Principles

1. **Native first.** Use the system's windows, toolbars, tabs, switches, menus, pop-up buttons and glass views before drawing your own. They already line up with the traffic lights, animate correctly, and handle accessibility and dark mode. Hand-placed chrome next to system chrome is the most common source of misalignment.
2. **Glass is for chrome, never content.** Toolbars, floating controls, popovers and panels are glass. Screenshots, documents, lists and settings rows sit on solid surfaces.
3. **One fill per level.** Inside a glass surface, a control may have one fill. Never put a box inside a box inside a row: a keycap sits directly in its row, not in a field inside the row.
4. **No dividers.** Rows, groups and toolbar sections are separated by space, never by lines.
5. **No empty space by accident.** A window is as big as its content. A settings page that holds three rows makes a short window, not a tall one with a gap at the bottom.
6. **Nothing overlaps.** Floating panels clamp against each other and the window edge. If they can't fit, the window grows; it never lets one panel cover another.
7. **Motion explains where things went.** The selection slides to the new item. A closed panel shrinks toward where it came from. No decorative motion.
8. **Fast, then soft.** About 80% of a movement happens in the first 150–250 ms, then a spring settles. Every animation is interruptible: input retargets it, never waits for it.

---

## 2. Signature: light and lens

Two small ideas make an app built on this system recognisable. They stay small on purpose.

**Light: the glint.** When an action *commits* (a shortcut recorded, a capture copied), a thin band of light sweeps once across that control.
- `motion.glint`: 600 ms, 105° angle, peak 55% white, ease-out. It runs once, never loops, and never fires for hover or navigation.
- Skip it when the action also closes the window (Done, Copy and close): nobody would see it.
- Reduce Motion: the control brightens for 200 ms instead.

**Lens: selection in custom bars.** Where a custom bar needs a selection (an editor's tool rail, a capture mode bar), the selected item sits under a **lens**: a raised tile 16% brighter than the glass, with a 0.5 pt highlight edge.
- The lens has no colour and no marker. The selected glyph takes the accent colour; that is the only colour.
- It glides with `motion.glide` and stretches up to 8% along its direction of travel. Every selection that moves between items (the tool lens, a colour ring, a sidebar row) uses the same `motion.glide`, so they all feel alike.
- Native controls (segmented controls, switches) keep their own selection. Don't add a lens to them.

**Accent pairs.** Each app defines an `ink` (its accent) and a `paper` (a pale tint of it).
- Glass chrome is tinted 3% toward `paper`.
- Glint: ink `#2F4BFF`, paper `#E6EBFF`; on dark backgrounds glyphs use the lighter ink `#7D93FF`.
- Every custom accent uses ink: selection handles, segmented-control selection, primary buttons. No stray system blue.

---

## 3. Platform

| macOS | Material | Notes |
|---|---|---|
| 27+ | `NSGlassEffectView` / `.glassEffect()` with interactive glass (`effectIsInteractive`, `.interactive()`) and concentric corners (`NSViewCornerConfiguration`) | Gate 27-only APIs with `#available(macOS 27, *)`. |
| 26 | Same, minus interactive glass and `cornerConfiguration` | Fake hover/press with the §6 tokens. The minimum. |

Everything here compiles with the **Command Line Tools only**. SwiftUI's `@State` is a macro the CLT can't expand: use `@StateObject` with an `ObservableObject`.

---

## 4. Materials

| Token | Use | Implementation |
|---|---|---|
| `glass.regular` | Default chrome: toolbars, floating panels, popovers | `NSGlassEffectView` (`.regular`) · `.glassEffect(.regular, in: shape)` |
| `glass.clear` | Controls floating over rich media (a screenshot, a photo) | `.clear` style, with dark appearance so the glyphs stay readable |
| `glass.prominent` | The single primary action in a group (Done, Check Now) | `.buttonStyle(.glassProminent)` tinted ink, or an ink capsule in AppKit. At most one per group |
| `surface.content` | What the user works on: canvas, document, image | Solid, never glass |
| `surface.card` | A group of settings rows | One rounded fill, `primary` at 5% opacity, radius 12. The rows inside share it: no per-row fill, no gaps, no lines |

Rules:
- Glass elements less than 12 pt apart go in one container, so they merge instead of overlapping.
- Text and symbols on glass use vibrant label colours, never fixed greys.
- Leave shadows to the system. Don't add drop shadows to glass.

---

## 5. Shape, space, type, colour

**Radius: concentric.** An inner radius is the outer radius minus the inset between them. On 27, let `NSViewCornerConfiguration` compute it.

| Token | pt | Use |
|---|---|---|
| `radius.xs` | 6 | Keycaps, badges |
| `radius.sm` | 8–10 | Thumbnails, tiles |
| `radius.md` | 12 | Settings cards |
| `radius.lg` | 18–20 | Floating panels |
| `capsule` | h/2 | Buttons, fields, chips under 44 pt tall |

**Spacing:** 4 pt grid: 4 · 8 · 12 · 16 · 20 · 24.
- Settings: 20 pt page margin, 18 pt between groups, 6 pt from a group title to its card.
- Rows: 34 pt for one line, 42 pt with a detail line, 12 pt side padding.

**Control heights:** 24 · 28 · 36 (top row capsules) · 44 (floating toolbars over content).

**Type:** SF Pro only.

| Style | Size / weight | Use |
|---|---|---|
| `title` | 20 semibold | App name in About |
| `headline` | 12 semibold, secondary | Group titles, above the card |
| `body` | 13 regular | Labels, values |
| `footnote` | 11 regular, secondary | Notes under a card |
| `mono` | SF Mono / monospaced digits | Sizes, durations, zoom |

---

## 6. Motion tokens

Springs, written `(duration, bounce)`. SwiftUI: `.spring(duration:bounce:)`. Core Animation: `CASpringAnimation(perceptualDuration:bounce:)`.

| Token | (duration, bounce) | Use | Src |
|---|---|---|---|
| `motion.snap` | (0.12, 0) | Hover fills, press | M |
| `motion.glide` | (0.35, 0.1) | A selection moving to its new item: the tool lens, a colour ring, a sidebar row; a floating bar changing width | P (snap was too quick) |
| `motion.quick` | (0.25, 0) | Cross-fades, page swaps, dismissals | M |
| `motion.smooth` | (0.35, 0.05) | Window resize, panel slide-in, re-layout | M |
| `motion.bouncy` | (0.4, 0.2) | Panels and popups appearing, keycaps dropping in | M |
| `motion.push` | (0.45, 0.1) | Anything that follows a finger and then flings | M |
| `motion.glint` | 600 ms ease-out | The light sweep (§2) | P |

| Token | Value | Use |
|---|---|---|
| `scale.press` | 0.97 | Pressed buttons |
| `scale.appear` | 0.94 → 1 | Panels appearing from an anchor |
| `stretch.lens` | ≤ 8% | The lens while it moves |
| `fade.options` | 250 ms ease-out | New options fading in as their bar changes width |
| `delay.stagger` | 20 ms per item, max 6 | Toolbars and chrome appearing |

Start every animation from the current presentation value. Never ignore or queue input while something animates.

---

## 7. Patterns

### Settings window
- **A sidebar with coloured icon tiles**, as in System Settings: each page has a 22 pt rounded tile in its own colour with a white glyph. This is the one place colour is decorative; it makes pages quick to find.
- Built natively: `NSSplitViewController` with a sidebar item, so the traffic lights sit where the system puts them. The page title sits in the title-bar row, level with them.
- One selection shape glides between rows (`motion.glide`). No dot, no accent fill.
- Pages swap with a cross-fade (`NSTabViewController`, tabless, `.crossfade`).
- Few pages, each with enough in it. Merge thin pages (two rows is not a page). Glint: General, Shortcuts, Capture, Editing, History, About. App-level things (version, updates, source) live in About.
- **The window fits each page.** On a page switch it resizes to the page's height (never shorter than the sidebar) with `motion.smooth`, keeping its top edge still. A row shown or hidden re-fits it.
- **Groups:** a `headline` title above, one `surface.card` holding the rows, an optional `footnote` below. Rows have the label on the left and the control on the right.
- **Controls in rows:** small native switches, menu pop-ups, segmented controls, plain buttons. The primary action is `glass.prominent`.
- **Shortcut recorder:** the shortcut shows as bare keycaps in the row (`radius.xs`, 9% fill, 0.5 pt edge). No field around them. While recording: a capsule reading "Press keys…" with a soft ink light running around it (the only allowed loop). Keys drop in with `motion.bouncy`; the new shortcut glints.
- Changes apply instantly. No Save button.

### Floating toolbars over content (editors)
- A top row of glass capsules: history and zoom on the left, the document name centred, export actions and the primary Done on the right.
- A tool rail on the left with the lens on the selected tool.
- One inspector at the bottom for the current tool's options. It centres on the canvas but clamps clear of the rail; if it still can't fit, the window grows to fit it.
- Switching tools: if the new tool has the same options, nothing moves. If they differ, the inspector's glass glides to its new width (`motion.glide`) and the new options fade in (`fade.options`). It never pops or jumps.
- A control that survives across tools (the colour row) is the same view throughout, so its selection ring glides instead of being redrawn.
- Nothing else lives in the bottom corners, so nothing can collide with the inspector.
- Choices that are visual (line widths, shapes) are shown as what they look like, in a small glass **popover** above the button, with the lens on the current one. Images in `NSMenu` items don't render on macOS 27, so menus are for text choices only.
- Menus from a bottom bar open **upward**, fully above their button.
- Tiles in a grid all share one shape and fill style. An "add" tile is a quiet filled tile with a `+`, aligned with the grid, not a dashed outline.

### Floating panels and popups
- **Appear** from their anchor with `scale.appear` and `motion.bouncy`. **Dismiss** with `motion.quick` to 0.97 and opacity 0.
- When one of several stacked panels leaves, the rest reflow with `motion.smooth`.
- Hover chrome lives in one glass container and appears with `delay.stagger`.
- Editable values in a bar (a W × H size) are quiet capsules (8% fill, no bezel, no focus ring), not bordered boxes.

### Hover and press
- 27: interactive glass gives the response.
- 26: hover adds a 6% `labelColor` fill (`motion.snap`); press scales to `scale.press`.

---

## 8. Iconography

- SF Symbols first: regular weight at 13 pt in rows, medium at 15–18 pt in toolbars.
- Custom glyphs sit on the SF Symbols grid with round caps and joins.
- Glyphs are monochrome; only the selected one takes ink. The exception is a settings sidebar, whose pages get coloured tiles (§7).

---

## 9. Accessibility

| Setting | Behaviour |
|---|---|
| **Reduce Motion** | Slides, scales, bounce and the lens's travel become a `motion.quick` cross-fade in place. The glint becomes a 200 ms brighten. |
| **Reduce Transparency** | The system makes glass opaque by itself. Nothing to do. |
| **Increase Contrast** | 1 px `separatorColor` border on glass surfaces. The primary action stays a solid ink fill with a white label. |
| **Keyboard** | Every hover action is reachable by keyboard. Esc closes, Return triggers the primary action. |

Read these from `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` / `…IncreaseContrast`, and observe `accessibilityDisplayOptionsDidChangeNotification`.

---

## 10. Implementation sketch

```swift
import AppKit
import SwiftUI

/// Motion tokens: one (duration, bounce) pair each, usable by SwiftUI and Core Animation alike.
enum Motion {
    case snap, quick, smooth, bouncy, push

    var spec: (duration: Double, bounce: Double) {
        switch self {
        case .snap:   (0.12, 0)
        case .quick:  (0.25, 0)
        case .smooth: (0.35, 0.05)
        case .bouncy: (0.40, 0.2)
        case .push:   (0.45, 0.1)
        }
    }

    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var animation: Animation {
        Motion.reduced ? .easeOut(duration: 0.15) : .spring(duration: spec.duration, bounce: spec.bounce)
    }
}

/// A glass surface: subviews go in `content`.
final class GlassView: NSView {
    let content = NSView()
    init(frame: NSRect, radius: CGFloat) {
        super.init(frame: frame)
        let glass = NSGlassEffectView(frame: bounds)
        glass.cornerRadius = radius
        glass.contentView = content
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)
    }
    required init?(coder: NSCoder) { fatalError() }
}
```
