# Glass & Motion: a design system for macOS apps

A shared design language for native Mac apps, built on Liquid Glass. It is app-agnostic: the tokens and patterns below apply to any menu bar utility, settings window, editor or floating panel. Each app adds only its own accent colour and icon.

It started from studying well-made Liquid Glass apps: Loop's and Radian's settings windows and Radian's browser chrome, recorded live, plus a screen recording of Radian's settings. Those set the bar for timing and polish. They are not the template. The system has its own signature, **light, lens and depth** (§1b): selection is a lens, not a pill; going deeper rises toward you instead of sliding sideways; and a committed action leaves a glint of light on the glass.

Each value carries a source tag:

- **M**: measured from 60 fps screen recordings.
- **A**: the platform default, from the API.
- **P**: proposed here and still to be tuned by eye.

---

## 1. Principles

1. **Glass is for chrome, never content.** Toolbars, sidebars, floating controls, popovers and panels are glass. Screenshots, documents, lists and text sit on solid surfaces underneath.
2. **One surface, one material.** Never stack glass on glass. Group nearby glass elements in a container, so they merge and split as a single material instead of overlapping.
3. **Motion explains where things went.** The selection lens slides to the new row. A drilled-in page rises above its parent, and the parent recedes behind it. A closed panel shrinks toward where it came from. Avoid motion that is only decorative.
4. **Fast, then soft.** About 80% of a movement happens in the first 150–250 ms, then a spring settles quietly. Every animation is interruptible: input during a transition retargets it and never waits for it.
5. **Native first.** Use system switches, menus, pop-up buttons and glass views before drawing your own. They already have correct motion, accessibility and dark mode.
6. **Respect the user's settings.** Reduce Motion, Reduce Transparency and Increase Contrast each have a defined fallback (§9).

---

## 1b. Signature: light, lens, depth

These three ideas make an app built on this system recognisable. Everything else in the document serves them.

**Light: the glint.** When an action *commits* (Copy, Capture, Save, Done, a shortcut recorded), a thin band of specular light sweeps once across that control's glass, edge to edge.
- It uses `motion.glint`: 600 ms, 105° angle, peak 55% white, ease-out. It runs once, never loops, and never fires for hover or for actions that only navigate.
- It replaces most "✓ Done" toasts: the light *is* the confirmation. A short label change ("Copied") can accompany it.
- With Reduce Motion, the control brightens for 200 ms instead.

**Lens: selection.** The selected item sits under a raised, clear **lens** rather than a flat tinted pill.
- The lens is brighter glass, with a top highlight and a soft inner shadow at the bottom, so it reads as a magnifier lying on the surface.
- The selected glyph turns `accent`. A 4 pt accent **dot** marks the lens's leading edge in vertical lists, and its bottom edge in horizontal bars.
- The lens slides with `motion.snap` and stretches up to 8% along its direction of travel while moving.
- Tinted glass (`glass.tinted`) is kept for *actions*. Selection never uses it, so "chosen" and "do it" never look alike.

**Depth: going deeper comes toward you.** A subpage doesn't slide in from the side; it rises as a **sheet** over its parent.
- The parent recedes: scale 0.96, dimmed to 60% brightness, and the sheet keeps its title visible as a **lip** along the top edge.
- Click the lip, press Esc, or swipe down with two fingers to go back. There are no breadcrumbs and no back chevron.
- Each further level stacks one more sheet, up to three. The lips stay readable as a little stack of edges, so you always know how deep you are.

**Accent pairs.** Each app defines an `ink` (its accent) and a `paper` (a very pale tint of it).
- Glass chrome is tinted 3% toward `paper`, so every app's glass has a faint colour of its own, whatever is behind it.
- Glint's pair comes from its icon: ink `#2F4BFF`, paper `#E6EBFF`. On dark backgrounds, glyphs use a lighter ink, `#7D93FF`.

---

## 2. What was observed

*Inspiration, not specification: section 1b and the patterns in section 7 deliberately differ from these apps.*

These were recorded with `screencapture -v` at 60 fps; it records variable frame rate, so a frame is written only when pixels change. Durations run from the first changed frame to the last one. The delay between click and first change comes from the automation and is excluded. The windows were in the background during recording, so the colours are the inactive-window glass.

| Interaction | Behaviour | Duration | Src |
|---|---|---|---|
| Loop switch toggle | Knob slides with a spring and stretches about 15% wider mid-travel. The track colour cross-fades from grey to accent alongside it. | about 200 ms of visible travel; settled after about 530 ms | M |
| Loop sidebar → new page | The page content swaps immediately, with no slide. The selection highlight appears in place. | 1–3 frames | M |
| Radian (current build) sidebar → new page | Content swaps immediately. The selection highlight cross-fades from the old row to the new one. | about 290 ms | M |
| Radian (recording) sidebar | The selection pill **slides** between rows, with a slight stretch along the direction of travel. | about 120 ms per row | M |
| Radian drill-down (Tabs → Downloads) | The new page slides in from the right, fading and un-blurring. The old page slides a little left, fading and blurring. The old title **shrinks into an icon-only breadcrumb chip**, and the new title slides in beside it. | bulk of the movement in about 250 ms; spring settled after about 950 ms | M |
| Radian back (chip click) | Mirror of the drill-down. The chip grows back into the full title. | about 600 ms | M |
| Radian back (two-finger swipe, in the recording) | The page **follows the finger**, then finishes or cancels with the release velocity. | gesture-driven | M |
| Radian option cards (Simple / Compact) | The selection ring cross-fades to the other card. Each preview re-renders with a fade. | ring: about 80 ms; preview: about 800 ms | M |
| Radian browser sidebar collapse / expand | The sidebar slides out. The toolbar's glass capsules slide and resize to fill the gap. | about 330 ms / about 380 ms | M |
| Radian tab switch | Content swaps immediately. | 1 frame | M |
| Pop-up menus (both apps) | Standard NSMenu: opens instantly, no custom motion. | instant | M |
| Radian (recording) shortcut recorder | Clicking a shortcut pill morphs it into an accent "Type Keys" capsule in place. | short (about 150 ms) | M |
| Radian (recording) info chip | Hovering the `⌃Tab` chip shows a small glass tooltip just below it. | short | M |

**Shared structure in both apps:**
- A source-list sidebar of icon tiles with section headers.
- The page title, with its icon, sits in the title bar.
- Settings are grouped into inset rounded cards with hairline dividers between rows.
- Each row has its label on the left and its control or value on the right. A trailing chevron means the row drills in.
- Each group has a footnote in secondary text underneath it.

Hover and press states were not captured live, because background clicks don't move the pointer. Their values in §6 are **P**.

---

## 3. Platform tiers

| Tier | macOS | Material | Notes |
|---|---|---|---|
| **Full** | 27+ | `NSGlassEffectView` / `.glassEffect()` with interactive glass (`effectIsInteractive`, `.interactive()`) and concentric corners (`NSViewCornerConfiguration`) | Target this tier. |
| **Glass** | 26 | Same, minus interactive glass and `cornerConfiguration` | Fake the hover/press response with §6 tokens. |
| **Fallback** (kept: apps still support macOS 14) | 14–25 | `NSVisualEffectView` (`.hudWindow`, `.popover`, `.sidebar`) plus a 1 px hairline border | Same shapes and motion, flat blur. |

Every API above, including SwiftUI's `GlassEffectContainer`, `glassEffectID`, `.buttonStyle(.glass)`, `@Namespace`, and AppKit's `NSGlassEffectContainerView`, `NSBezelStyle.glass` and `CASpringAnimation(perceptualDuration:bounce:)`, was checked to compile with the **Command Line Tools only**, against the macOS 27 SDK.

---

## 4. Materials

| Token | Use | Implementation |
|---|---|---|
| `glass.regular` | Default chrome: toolbars, sidebars, popovers, panels, menus-like surfaces | `NSGlassEffectView(style: .regular)` · `.glassEffect(.regular, in: shape)` |
| `glass.clear` | Controls floating over rich media (over a screenshot, a photo, video) where the content must show through | `.clear` style; always pair with a dimming scrim behind text |
| `glass.tinted` | The single primary action in a group (Copy, Save, Done), never a selection | `.regular.tint(ink)`; at most **one** per group |
| `glass.lens` | The selected item in a sidebar, toolbar or segmented bar (§1b) | Clear glass, brighter than its surroundings (`.clear` with `effectIsInteractive` on 27; on 26, a 16% `labelColor` fill with a 1 pt top highlight), plus the `ink` dot |
| `surface.content` | What the user is working on: canvas, document, image, list content | Solid `windowBackgroundColor` / `controlBackgroundColor`, never glass |
| `surface.card` | Grouped settings rows inside a glass window | `quaternarySystemFill` over the window. Rows are separated by 2 pt gaps that show the window through, not by hairlines |

Rules:
- Glass elements less than `space.3` (12 pt) apart go in **one container** (`GlassEffectContainer(spacing:)` / `NSGlassEffectContainerView.spacing`). They then blend as they approach, and appearing elements morph out of their neighbours instead of popping in.
- Text and symbols on glass use **vibrant label colours** (`labelColor`, `secondaryLabelColor`), never fixed hex greys. Glass changes with what's behind it.
- Shadows are left to the system. Don't add drop shadows to glass views.

---

## 5. Shape, space, type, colour

**Radius: concentric.** An inner shape's radius is the outer radius minus the inset between them, so the curves stay parallel. On macOS 27, let `NSViewCornerConfiguration` compute it. Otherwise use `inner = max(outer − inset, radius.xs)`.

| Token | pt | Use |
|---|---|---|
| `radius.xs` | 6 | Keycaps, badges, small chips (**P**) |
| `radius.sm` | 10 | Rows inside cards, thumbnails (**P**) |
| `radius.md` | 14 | Cards, grouped sections (**P**, matches both apps' cards) |
| `radius.lg` | 20 | Popovers, floating panels (**P**) |
| `radius.window` | system | Windows: never hard-code it |
| `capsule` | h/2 | Every button, field, toggle, segmented control and chip under 44 pt tall |

**Spacing:** 4 pt grid. `space.1` 4 · `space.2` 8 · `space.3` 12 · `space.4` 16 · `space.5` 24 · `space.6` 32.
- Card inset from the window edge: `space.4`.
- Row height: 36 for a single line, 52 with a subtitle.

**Control heights:** `control.sm` 24 · `control.md` 28 · `control.lg` 36 · `control.xl` 44 (floating toolbars over content).

**Type:** SF Pro (system) only.

| Style | Size / weight | Use |
|---|---|---|
| `largeTitle` | 26 semibold | Page title in content |
| `title` | 15 semibold | Window/page title in title bar |
| `headline` | 13 semibold | Section header, selected row |
| `body` | 13 regular | Labels, values |
| `footnote` | 11 regular, `secondaryLabelColor` | Footnotes under groups |
| `mono` | SF Mono 12, tabular figures | Numeric values, durations, sizes, shortcuts |

**Colour:**
- Each app supplies one `ink` and `paper` pair (§1b). "Accent" in this document means `ink`.
- Everything else uses system semantic colours, which already adapt to light/dark and Increase Contrast.
- Destructive actions use `systemRed`, only on the confirming control.
- Sidebar glyphs are **monochrome** (`secondaryLabelColor`). Only the selected one takes `ink`. Colour is kept for meaning, not for decoration.

---

## 6. Motion tokens

All motion uses **springs**, written as `(duration, bounce)`. Both frameworks take the same pair:
- SwiftUI: `.spring(duration: d, bounce: b)`
- Core Animation: `CASpringAnimation(perceptualDuration: d, bounce: b)`
- AppKit: `NSAnimationContext` with `allowsImplicitAnimation`, through the CA spring

Never use linear motion except for progress bars.

| Token | (duration, bounce) | Use | Src |
|---|---|---|---|
| `motion.snap` | (0.12, 0) | Selection lens between rows, hover fills, press scale, focus rings | M (pill ≈ 120 ms) |
| `motion.quick` | (0.25, 0) | Cross-fades, page content swap, ring/selection changes, tooltips, dismissals | M (highlight ≈ 290 ms) |
| `motion.smooth` | (0.35, 0.05) | Sidebar collapse, panel resize, window height change, toolbar re-layout | M (330–380 ms) |
| `motion.bouncy` | (0.4, 0.2) | Toggles, glass morphs, popover/panel **appear**, keycaps dropping in, option cards lifting | M (toggle ≈ 530 ms to settle) |
| `motion.push` | (0.45, 0.1) | Sheets rising and settling (§1b depth), and anything that follows a finger and then flings | M (push ≈ 250 ms bulk, back ≈ 600 ms) |
| `motion.glint` | 600 ms ease-out (not a spring) | The light sweep on a committed action (§1b) | **P** |

| Token | Value | Use |
|---|---|---|
| `scale.press` | 0.97 | Pressed buttons and cards (**P**) |
| `scale.appear` | 0.94 → 1 | Popovers and panels appearing from an anchor (**P**) |
| `blur.transition` | 8 pt → 0 | Pages and panels entering, 0 → 8 pt leaving (**M**: visible blur in drill-down) |
| `depth.recede` | scale 0.96, brightness 60%, blur 2 pt | A parent page behind its sheet (**P**) |
| `depth.lip` | 34 pt | How much of each parent stays visible above a sheet (**P**) |
| `stretch.lens` | ≤ 8% along the direction of travel | The lens while it moves (**P**) |
| `delay.tooltip` | 0.5 s | Hover before a tooltip shows (**P**) |
| `delay.stagger` | 20 ms per item, max 6 items | Lists and toolbars appearing (**P**) |

**Interruptibility:**
- Start every animation from the current presentation value, never the model value. A new click mid-transition retargets the spring, and its velocity carries over.
- Never ignore or queue input while something animates.

---

## 7. Patterns

### Sidebar (peer pages)
- Monochrome glyphs with no icon tiles. Sections are separated by space, not header labels; a sidebar short enough to scan doesn't need them.
- The **lens** (§1b) is one shape that slides to the new row with `motion.snap` and `stretch.lens` (SwiftUI: `matchedGeometryEffect`/`glassEffectID`; AppKit: one layer whose frame animates). The selected glyph turns `ink`, and the ink dot rides the lens's leading edge.
- The page content swaps with a `motion.quick` cross-fade and a 4 pt rise. Peer pages never move sideways or rise, because those mean "deeper".
- The page title is the first thing in the content (`largeTitle`), not in the title bar. It scrolls away with the content, and a compact copy fades into the title bar once it passes under it.

### Going deeper: sheets (§1b depth)
- A **More** row (a row whose value ends in `›`) opens a sheet. The sheet rises from 40 pt below with opacity 0 → 1 (`motion.push`). Its parent recedes (`depth.recede`) at the same time.
- The parent's title stays readable in the `depth.lip` strip above the sheet. Click it to go back. Esc and a two-finger swipe down do the same; the swipe tracks the finger 1:1, then completes or cancels by release velocity.
- The sheet has its own `title` at its top and the same grouped content as any page. It has no back button and no breadcrumbs.
- Sheets stack up to three deep. Beyond that, the design needs fewer levels.

### Grouped settings
- Content is set in cards (`surface.card`, `radius.md`). Rows are separated by 2 pt gaps, not hairlines, so each row reads as its own little slab of glass. Each row has its label on the left and its control on the right.
- **Each group's title sits inside its card**, in small-caps `footnote` at the top left. The group's explanation follows as the last line inside the card, not floating underneath it.
- Values that open a menu sit in a quiet capsule (`control.sm`, 8% fill) with the value and a small ⌄. Rows that open a sheet end in `›`.
- Changes apply instantly, with no Save button. A change that takes effect elsewhere (a new shortcut, a reset) gets the glint on its row.

### Controls
- **Switch:** the native `NSSwitch` / `Toggle(.switch)`. It already performs the measured toggle (knob stretch plus colour cross-fade). Don't redraw it.
- **Buttons:** capsule glass (`.buttonStyle(.glass)`, `NSBezelStyle.glass`). The primary one is `glass.tinted`. Icon-only buttons are circular at the control height.
- **Option cards** (picking between visual presets): the selected preview **lifts**: it rises 3 pt, gains the lens highlight along its top edge, and shows the ink dot under its caption (`motion.bouncy`). Unselected previews sit at 70% opacity. There is no outline ring.
- **Shortcut recorder:** each key is its own keycap (`radius.xs`, `mono`, a 1 pt bottom edge so it reads as a key).
  - While listening, the keycaps sink flat and a soft ink light runs around the field's border (a 1.2 s loop, the only allowed loop, ending as soon as a key arrives).
  - Each pressed key drops in as a new keycap (`motion.bouncy`, staggered by `delay.stagger`). The finished shortcut gets the glint. Esc restores the old one.
- **Menus and pop-ups:** native `NSMenu`, no custom motion.
- **Tooltips:** a small glass capsule below the target, after `delay.tooltip`, fading with `motion.quick`.
- **Sliders:** native, with value ticks where values snap and the current value shown in a `mono` chip at the right.

### Floating panels and popups (transient UI: notifications, capture previews, HUDs)
- **Appear:** from their anchor (a screen corner, a button, the cursor), using `scale.appear`, opacity 0 → 1 and `blur.transition`, with `motion.bouncy`.
- **Dismiss:** `motion.quick` to scale 0.97 and opacity 0, toward the anchor. A swipe-to-dismiss tracks the finger and then flings with the release velocity.
- **Stacking:** when one of several stacked panels leaves, the rest reflow with `motion.smooth`.
- **Hover chrome** (actions that appear over a panel on hover) lives in one glass container, so the buttons **morph out of each other** instead of fading in individually. Stagger them by `delay.stagger`.

### Floating toolbars over content (editors)
- One glass container per toolbar. Tool groups that appear or disappear with a mode change morph within it (`motion.bouncy`).
- The selected tool gets the lens (`motion.snap`). Tool actions that finish something (Done, Copy, Save) get the glint. An inspector for that tool grows out of the toolbar edge (`motion.smooth`), not from the middle of the screen.
- Toolbars float over the canvas with `space.3` clearance. The canvas itself stays a solid surface.

### Hover and press (P: not observed live)
- On macOS 27, interactive glass (`effectIsInteractive` / `.interactive()`) provides the hover and press response.
- On 26 and the fallback tier:
  - Hover adds a 6% `labelColor` fill (`motion.snap`).
  - Press scales to `scale.press` (`motion.snap`) and releases with `motion.bouncy`.

---

## 8. Iconography

- SF Symbols first: regular weight at 13 pt in rows, medium at 15 pt in toolbars. Use hierarchical rendering in sidebars.
- Custom glyphs are drawn on the SF Symbols grid with round caps and joins, so they sit naturally next to the symbols.
- Sidebar glyphs stand alone: no coloured tiles. They are `secondaryLabelColor`, and `ink` when selected.

---

## 9. Accessibility substitutes

| Setting | Replace | With |
|---|---|---|
| **Reduce Motion** | Slides, scales, blurs, bounce, the selection lens's travel, sheets rising, the glint | A `motion.quick` cross-fade in place. Sheets fade in over a dimmed parent without moving. The glint becomes a 200 ms brighten. Springs drop to bounce 0. Gesture tracking still follows the finger, without the fling overshoot. |
| **Reduce Transparency** | Glass | The system makes `NSGlassEffectView` opaque by itself. For the fallback tier, swap `NSVisualEffectView` for solid `windowBackgroundColor`. |
| **Increase Contrast** | Hairlines, tinted glass | 1 px `separatorColor` borders on all glass and cards. The primary action becomes a solid accent fill with a contrasting label. |
| **Keyboard** | Pointer-only affordances | Every hover action is reachable by keyboard. Focus rings use `motion.snap`. Esc closes or goes back, and Return triggers the primary action. |

Read these with `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` / `…ReduceTransparency` / `…IncreaseContrast`. Observe `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification`, because users toggle them while apps run.

---

## 10. Implementation sketch

A single file each app can copy:

```swift
import AppKit
import SwiftUI
import QuartzCore

/// Motion tokens. Each is one (duration, bounce) pair, usable by SwiftUI and Core Animation alike.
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

    func caAnimation(_ keyPath: String) -> CABasicAnimation {
        if Motion.reduced {
            let a = CABasicAnimation(keyPath: keyPath)
            a.duration = 0.15
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            return a
        }
        let a = CASpringAnimation(perceptualDuration: spec.duration, bounce: spec.bounce)
        a.keyPath = keyPath
        return a
    }
}
```

Glass helpers follow the same pattern: a `GlassPanel` NSView that picks the tier from §3 at runtime (`if #available(macOS 26, *)`) and applies the Reduce Transparency and Increase Contrast rules from §9 in one place.
