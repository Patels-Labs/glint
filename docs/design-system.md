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
4. **No dividers.** Rows and groups are separated by space, never by lines. The one exception is a single bar holding unrelated groups (a capture mode bar, an editor's options bar): a short hairline between groups, never across the full height.
5. **No empty space by accident.** Floating panels and bars are as big as their content. A window that switches between pages (Settings) keeps one fixed size instead, because a resizing window can't be made to feel smooth; fill its pages so none of them looks empty.
6. **Nothing overlaps.** Floating panels clamp against each other and the window edge. If they can't fit, the window grows; it never lets one panel cover another.
7. **Motion explains where things went.** The selection slides to the new item. A closed panel shrinks toward where it came from. No decorative motion.
8. **Fast, then soft.** About 80% of a movement happens in the first 150–250 ms, then a spring settles. Every animation is interruptible: input retargets it, never waits for it.
9. **Input first.** A click shows its result in the next frame, however fast the user clicks. Selections respond on mouse down. Work that would delay a frame (decoding images, rebuilding a page) happens before it's needed or off the main thread.

---

## 2. Signature: light and lens

Two small ideas make an app built on this system recognisable. They stay small on purpose.

**Light: the glint.** When an action *commits* (a shortcut recorded, a capture copied), a thin band of light sweeps once across that control.
- `motion.glint`: 600 ms, 105° angle, peak 55% white, ease-out. It runs once, never loops, and never fires for hover or navigation.
- Skip it when the action also closes the window (Done, Copy and close): nobody would see it.
- Reduce Motion: the control brightens for 200 ms instead.

**Lens: selection in custom bars.** Where a custom bar needs a selection (an editor's tool rail, a capture mode bar), the selected item sits under a **lens**: a raised tile 16% brighter than the glass, with a 0.5 pt highlight edge.
- The lens has no colour and no marker. The selected glyph takes the accent colour; that is the only colour.
- It glides with `motion.glide` and stretches up to 8% along its direction of travel.
- Other moving selections follow the same idea at their own speed: a colour ring hops between close neighbours (`motion.hop`), and a sidebar highlight follows clicks (`motion.follow`) so it never trails behind fast input.
- Native controls (segmented controls, switches) keep their own selection. Don't add a lens to them.

**Accent: the user's, not ours.** `ink` (the accent) follows the macOS accent colour until the user picks one in Settings (the Mac's own hues: blue, purple, red, orange, yellow, green, graphite). No "same as macOS" swatch, and no two swatches close enough to confuse (pink sits too near red, so it's out). Don't impose a brand colour on people's tools.
- `light` is ink mixed 30% toward white, for glyphs on dark glass; `paper` is ink mixed 88% toward white, a faint tint for glass.
- Read the accent when drawing, never cache it in a constant: it changes with the setting and with System Settings.
- Every custom accent uses ink: selection handles, segmented-control selection, primary buttons.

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
| `motion.hop` | (0.26, 0.18) | A small marker skipping between close neighbours (the colour ring). It stretches up to 25% along its travel and settles round | P |
| `motion.follow` | (0.22, 0) | A selection that must keep up with rapid clicks: the settings sidebar highlight | P |
| `motion.glide` | (0.35, 0.1) | A selection moving to its new item (the tool lens, the capture mode lens); a floating bar changing width | P (snap was too quick) |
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
| `fade.options` | out over the first 35% of the glide, in from 25% to 80% | Options leaving and arriving while their bar changes width |
| `page.switch` | old page out in 60 ms; new page in over 180 ms, rising 8 pt (both ease-out) | Switching settings pages. No blur: blurring a whole page halves the frame rate |
| `delay.stagger` | 20 ms per item, max 6 | Toolbars and chrome appearing |

Start every animation from the current presentation value. Never ignore or queue input while something animates.

---

## 7. Patterns

### Settings window
- **One sheet of glass.** The window is non-opaque with an `NSGlassEffectView` as its content (tinted 40% toward the window background so text reads over anything). This is the place to be generous with glass: it's what makes the app feel like it belongs to the desktop.
- **Fixed size** (Glint: 780 × 580). Pages scroll if they're taller; the window never resizes between pages.
- **A macOS 27 sidebar**, not the floating macOS 26 one: full height against the window's edge, on the clearest glass in the window. The page beside it is frosted further (window background at 45%), so the sidebar reads as the glassy part with no divider line. The traffic lights sit in the sidebar's head; the app places them and re-places them when the window's key state or size changes.
- **Coloured icon tiles**, as in System Settings: each page has a 22 pt rounded tile in its own colour with a white glyph. This is the one place colour is decorative; it makes pages quick to find.
- **One selection shape** slides between rows (`motion.follow`). No dot.
- **Switching keeps up with any click speed.** A row selects on mouse down. Every page is built once and kept, so a switch is only `page.switch`: no rebuild, no blur. Pages load nothing heavy as they appear (History decodes its thumbnails in the background when the window opens, and keeps them).
- Few pages, each with enough in it. Merge thin pages (two rows is not a page). Glint: General, Shortcuts, Capture, Editing, History, About. App-level things (version, updates, source) live in About; the accent picker lives in General → Appearance.
- **Groups:** a `headline` title above, one `surface.card` holding the rows, an optional `footnote` below. Rows have the label on the left and the control on the right.
- **Controls in rows:** small native switches, menu pop-ups, segmented controls, plain buttons. The primary action is `glass.prominent`.
- **Accent picker:** a row of 18 pt swatches; the current one gets a white centre dot and a ring.
- **Shortcut recorder:** the shortcut shows as bare keycaps in the row (`radius.xs`, 9% fill, 0.5 pt edge). No field around them. While recording: a capsule reading "Press keys…" with a soft ink light running around it (the only allowed loop). Keys drop in with `motion.bouncy`; the new shortcut glints. Leaving the page stops recording.
- Changes apply instantly. No Save button.
- **SwiftUI pitfalls:** a setting that recolours the page (the accent) lives in an `ObservableObject`, not `@AppStorage`, which stopped redrawing after a change. Hand SwiftUI fresh `NSColor`s: it caches a dynamic `NSColor` and won't redraw when its value changes.

### Floating toolbars over content (editors)
- A top row of glass capsules: history and zoom on the left, the document name centred, export actions and the primary Done on the right.
- A tool rail on the left with the lens on the selected tool.
- One inspector at the bottom for the current tool's options. It centres on the canvas but clamps clear of the rail; if it still can't fit, the window grows to fit it.
- Switching tools is one motion, studied frame by frame:
  - If the new tool has the same options, nothing moves.
  - Otherwise the glass glides to its new frame (`motion.glide`) and **clips everything inside it**: nothing ever shows outside the glass, so options can't appear before the glass has room for them.
  - The options ride the glass's leading edge, so the colour row slides with it rather than jumping.
  - Options both tools share at the same place (the leading run: colour row, line width) stay put. Only the rest cross-fade, old out first, then new in as the glass opens (`fade.options`).
- A control that survives across tools (the colour row) is the same view throughout, so its ring moves (`motion.hop`) instead of being redrawn.
- Nothing else lives in the bottom corners, so nothing can collide with the inspector.
- Choices that are visual (line widths, shapes) are shown as what they look like, in a small glass **popover** above the button, with the lens on the current one. Images in `NSMenu` items don't render on macOS 27, so menus are for text choices only.
- Menus from a bottom bar open **upward**, fully above their button.
- Tiles in a grid all share one shape and fill style. An "add" tile is a quiet filled tile with a `+`, aligned with the grid, not a dashed outline.

### Floating panels and popups
- **Appear** from their anchor with `scale.appear` and `motion.bouncy`. **Dismiss** with `motion.quick` to 0.97 and opacity 0.
- When one of several stacked panels leaves, the rest reflow with `motion.smooth`.
- Hover chrome lives in one glass container and appears with `delay.stagger`.
- Editable values in a bar (a W × H size) are quiet capsules (8% fill, no bezel, no focus ring), not bordered boxes. The text is centred vertically in the capsule, while typing too: a plain `NSTextField` draws its text at the top of its box, so use a cell that centres it by the font's height.

### Handles you drag (crop frames, resize handles)
- **Generous grab zones.** An edge is grabbable along its whole length, 14 pt either side of the line; a corner along the whole length of its bracket. When zones overlap on a small frame, the nearest corner wins.
- **Handles drawn outside the content still work.** If a bracket sits outside the view that handles the drag, route presses within reach of it to that view.
- **Move by the drag, not to the pointer.** An edge moves by however far the pointer travelled, so grabbing slightly off the line never makes it jump.
- **A press just outside a frame resizes it**; only a press well away from it starts a new one.
- **The cursor tells you what a press will do:** resize arrows over a handle's zone, an open hand inside, a crosshair outside.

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
    case snap, follow, quick, hop, glide, smooth, bouncy, push

    var spec: (duration: Double, bounce: Double) {
        switch self {
        case .snap:   (0.12, 0)
        case .follow: (0.22, 0)
        case .quick:  (0.25, 0)
        case .hop:    (0.26, 0.18)
        case .glide:  (0.35, 0.1)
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
