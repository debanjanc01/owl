<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/owl-dark.png">
    <img src="docs/owl.png" width="96" alt="Owl">
  </picture>
</p>

<h1 align="center">Owl</h1>

<p align="center">An ultra-light macOS menu bar app that shows what's running, what it's holding, and lets you kill it.</p>

---

Click the owl in your menu bar to see every process with:

- **Memory**: physical footprint, the same number Activity Monitor shows
- **Ports**: listening TCP ports
- **Audio**: 🎤 recording from a mic, 🔊 playing sound
- **Kill**: asks first, then quits cleanly (SIGTERM) or force kills (SIGKILL)

The owl turns orange while any app is using the microphone.

## Lightweight by design

| State | Memory |
| --- | --- |
| Idle in the menu bar | ~12 MB |
| Dropdown open | ~12 MB + ~26 MB for the dropdown |
| After closing | ~12 MB |

12 MB is the floor for any AppKit menu bar app. Owl stays there because the dropdown runs as a short-lived child process that exits when you close it, so its memory is always freed.

Other choices that keep it small:

- Process, memory and port data come straight from `libproc`; nothing shells out to `ps` or `lsof`.
- Per-app audio state comes from CoreAudio's process objects.
- Pure AppKit, no SwiftUI. A cell-based table, no alternating row colors (+16 MB), and type-to-filter instead of a text field (+10 MB that never unloads).
- The icon is drawn in code, with no image assets.

## Install

Requires macOS 14.2 or later and the Swift toolchain (Xcode or Command Line Tools).

```sh
git clone https://github.com/debanjanc01/owl.git
cd owl
./bundle.sh
open Owl.app
```

`bundle.sh` builds a release binary and wraps it in `Owl.app`, ad-hoc signed for local use. Owl has no Dock icon.

To start it at login, add `Owl.app` in **System Settings → General → Login Items**.

## Usage

- **Click the owl** to open or close the dropdown.
- **Type** to filter by name, PID or port. **Backspace** deletes, **Esc** clears the filter or closes the dropdown.
- **Click a column header** to sort. Sorted by memory by default.
- **Click elsewhere** to close it, like a menu.

## Limitations

- Ports are only visible for processes you own. Those owned by root or other users show memory but not ports.
- You can only kill processes you own.
- Camera and screen recording aren't shown. macOS has no clean per-app signal for either.
