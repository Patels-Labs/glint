<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Glint icon"></p>

<h1 align="center">Glint</h1>

<p align="center">Fast, local-only screenshots for macOS. Capture, annotate, pin, and share without an account or a cloud.</p>

<p align="center"><a href="https://github.com/Patels-Labs"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Patels-Labs/.github/main/brand/badge-on-dark.png"><img alt="A Patel's Labs project" src="https://raw.githubusercontent.com/Patels-Labs/.github/main/brand/badge-on-light.png" height="40"></picture></a></p>

Glint lives in your menu bar. Take a screenshot and it shows up as a small popup in the corner of your screen. Copy it, save it, drag it into another app, or open it in the editor to mark it up.

## Features

- **Capture**: area, previous area, fullscreen, window, self-timer, and the **Capture Bar**, a selection overlay with capture modes and exact W × H fields.
- **Popup**: every capture appears as a card at the edge of the screen. Hover for Copy, Save, Annotate, Pin and Extract Text. You can also drag it into any app, swipe it away, or press Space for Quick Look.
- **Editor**: a canvas-first window with a floating tool rail.
  - Rectangles, ellipses, lines, arrows (standard, fancy, curved, double), text in several styles, pixelate and blur, spotlight, numbered counters, pencil and marker.
  - Crop and resize.
  - A background tool for padding, gradients, wallpapers, shadow and rounded corners.
- **Device frames**: put a capture inside a Mac window (with its title), a browser (with an address bar), a MacBook, an iPhone or an iPad, in light or dark. Frames are drawn as vectors, so they stay sharp at any size.
- **Post cards**: turn a capture into a social post: an X, LinkedIn, Instagram or Bluesky post (light or dark) with your avatar, name, handle and text, and the screenshot as the attached image. Export it as-is or at exactly X/Twitter, LinkedIn, Open Graph, Square, Story or README-banner size. Your name, handle and avatar are remembered.
- **Code cards**: paste code and get a syntax-coloured window image (Swift, JavaScript/TypeScript, Python, Go, Rust, JSON, Shell, HTML/CSS, SQL, auto-detected) in four themes. It opens in the editor like any capture, so frames and share cards work on it too.
- **Pins**: float any screenshot above your windows. Zoom it, change its opacity, or lock it so clicks pass through.
- **Text recognition**: select an area and its text is copied to your clipboard.
- **Scrolling capture**: scroll by hand or turn on Auto-Scroll. Glint stitches the frames into one tall image and shows a live preview.
- **Capture history**: browse past captures and bring any of them back as a popup.
- **Settings**: after-capture actions, recordable shortcuts, popup position and auto-close, pin style, history retention.

Everything stays on your Mac: captures are saved locally, and Glint makes no network requests.

## Default shortcuts

| Action | Shortcut |
|---|---|
| Capture Bar | ⌃⇧2 |
| Capture Area | ⌃⇧4 |
| Capture Previous Area | ⌃⇧6 |
| Capture Fullscreen | ⌃⇧3 |
| Capture Window | ⌃⇧5 |
| Self-Timer | ⌃⇧7 |
| Capture Text | ⌃⇧1 |

You can change all of them in Settings → Shortcuts. Scrolling Capture, Capture History and Restore Last Capture have no shortcut until you set one.

In the editor, single letters pick tools: V select, R rectangle, F filled rectangle, E ellipse, L line, A arrow, T text, P pixelate, H spotlight, C counter, D pencil, M marker. K crops and B opens the background panel.

## Install

Download the latest `Glint-<version>.dmg` from [Releases](../../releases) and drag Glint to Applications.

Releases from v0.2.2 on are signed with a Developer ID and notarized by Apple, so they open like any other app.

Glint updates itself: it checks for new versions in the background (or use **Check for Updates…** in the menu bar menu) and installs them when you say so. You can turn automatic checks off in Settings → General.
On first use, Glint asks for:
- **Screen Recording**, to take screenshots.
- **Accessibility**, for the popup's hover shortcuts, swipe-to-dismiss, Auto-Scroll, and Esc/Return in the overlays.

Requires macOS 26 (Tahoe) or later. Glint 0.4.0 is the last release for macOS 14–25.

## Build from source

You need Xcode 26 or later. Open `Glint.xcodeproj` to work in Xcode, or build from the terminal. The project is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`); `build.sh` regenerates it when `project.yml` changes. Xcode can't build in a folder whose path contains a `:`.

```bash
./build.sh        # builds build/Glint.app
./build.sh run    # builds and relaunches it
./build.sh release  # Developer ID-signed, notarized and stapled build/Glint-<version>.dmg
build/Glint.app/Contents/MacOS/Glint --self-test
build/Glint.app/Contents/MacOS/Glint --demo-editor   # opens the editor on a generated sample image
```

`build.sh release` needs a "Developer ID Application" certificate in your keychain and a notarytool profile named `notary`, saved once with `xcrun notarytool store-credentials notary --key AuthKey_<id>.p8 --key-id <id> --issuer <issuer id>`.

`build.sh` signs with your first "Apple Development" identity when you have one. A stable signature keeps the Screen Recording permission across rebuilds; without one, it signs ad hoc.

Releases come from [release-please](https://github.com/googleapis/release-please). Merged commits follow [Conventional Commits](https://www.conventionalcommits.org) (`feat:`, `fix:`, …), and release-please keeps a release PR open with the next version and changelog. The release notes (in the update window and on the GitHub release) are written for you: whenever release-please updates its PR, `release-notes/write.py` turns the commits since the last release into `release-notes/<version>.md` on that PR (`feat:` → New, `perf:` → Improved, `fix:` → Fixed, each linking its PR, then the release's contributors, with first-time contributors called out), so you see them before merging. A PR can word its own line with `Release note: <text>` in its description, or leave itself out with `Release note: none`; to write a release's notes yourself, add that file on main. Merging it tags the version and makes a draft release; the **release** workflow then builds, signs, notarizes and publishes `Glint-<version>.dmg` with Sparkle's `appcast.xml` (installed copies read `releases/latest/download/appcast.xml`). It needs the repository secrets `DEVELOPER_ID_P12`, `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY_P8`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` and `SPARKLE_PRIVATE_KEY`. Every PR and push to `main` runs `./build.sh` in the **ci** workflow.

## Project layout

```
Sources/Glint/
  App/       menu bar app, hotkeys, settings (+ window), self-test, demo mode
  Capture/   screencapture / ScreenCaptureKit capture, OCR, scrolling stitcher
  Output/    clipboard, save, file naming
  Popup/     popup cards
  Pin/       pinned screenshots
  Editor/    editor, hand-drawn icons, background tool
  Overlay/   Capture Bar, capture history, scrolling session
Resources/   Info.plist, icons (+ icons.py: one drawing -> AppIcon.icns and the menu bar SVG)
```

## Contributing

Issues and pull requests are welcome. Keep changes small and focused. Run `--self-test` before you open a pull request, and include a screenshot for UI changes. `--demo` and `--demo-editor` let you work on the UI without capturing your own screen.

## License

Copyright (C) 2026 Heet Patel

Glint is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

Glint is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the [GNU General Public License](LICENSE) for more details.
