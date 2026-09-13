# OpenWindowManager

A minimal hotkey-only window manager for **macOS Tahoe (26)** and later. Pure Swift — no third-party dependencies, no GUI.

## Features

### Resize focused window (`⌃⌥`)

| Shortcut | Landscape (horizontal) | Portrait (vertical) |
|----------|------------------------|---------------------|
| `⌃⌥←` | Left half | Left half *(same)* |
| `⌃⌥→` | Right half | Right half *(same)* |
| `⌃⌥↑` | Upper half | Upper half *(same)* |
| `⌃⌥↓` | Lower half | Lower half *(same)* |
| `⌃⌥Z` | Center half (horizontal) | Center half (vertical) |
| `⌃⌥D` | Left third | Top third |
| `⌃⌥F` | Center third | Middle third |
| `⌃⌥G` | Right third | Bottom third |
| `⌃⌥E` | Left two-thirds | Top two-thirds |
| `⌃⌥R` | Center two-thirds | Middle two-thirds |
| `⌃⌥T` | Right two-thirds | Bottom two-thirds |
| `⌃⌥H` `J` `K` `L` | Quarters left → right | Quarters top → bottom |
| `⌃⌥⏎` | Fill screen | Fill screen |
| `⌃⌥[` | Stretch height (keep width & x) | Stretch width (keep height & y) |

A display is treated as **portrait** when its usable height is greater than its width.

### Nudge focused window

Hold `,` or `.` to keep moving. Release to stop.

| Shortcut | Landscape (horizontal) | Portrait (vertical) |
|----------|------------------------|---------------------|
| `⌃⌥,` / `⌃⌥.` | 20px left / right | 20px up / down |
| `⌃⌥⌘,` / `⌃⌥⌘.` | 1px left / right | 1px up / down |
| `⌃⌥⇧,` / `⌃⌥⇧.` | 50px left / right | 50px up / down |

Size is unchanged. On a portrait display, left/right become up/down.

### Move window (`⌃⌥⌘`)

| Shortcut | Action |
|----------|--------|
| `⌃⌥⌘←` | Previous display (left). On a single display, previous Space. |
| `⌃⌥⌘→` | Next display (right). On a single display, next Space. |

Size is preserved when moving. Multi-monitor moves use only the public Accessibility API (no private CGS calls) so they stay stable.

## Requirements

- macOS 15+ (developed on macOS 26 Tahoe)
- Accessibility permission
- Swift 6 / Xcode command-line tools

## Build & run

```bash
swift build -c release
.build/release/OpenWindowManager
```

Or during development:

```bash
swift run OpenWindowManager
```

On first launch, macOS prompts for **Accessibility**. Grant it under:

**System Settings → Privacy & Security → Accessibility**

Enable **OpenWindowManager.app** (Launch Agent) or Terminal / your shell (if you launch via `swift run`). Then restart the process.

If the toggle is already on but every hotkey still asks, the grant is stale (macOS keys it to the binary signature). Turn it **off**, remove the entry, add `~/Applications/OpenWindowManager.app`, turn it **on**, then restart.

Quit with `Control+C`.

## Change hotkeys

Bindings are saved in:

`~/Library/Application Support/OpenWindowManager/hotkeys.json`

Only keys you change are stored there. Everything else stays at the factory default.

If you installed the Launch Agent, `~/.local/bin/OpenWindowManager` is a symlink to the app binary — either path works.

```bash
# See every action and its current shortcut
.build/release/OpenWindowManager --list-hotkeys

# Quotes protect keys the shell treats specially ([ , . +)
.build/release/OpenWindowManager --set-hotkey fill 'ctrl+option+space'
.build/release/OpenWindowManager --set-hotkey stretch 'ctrl+option+p'
.build/release/OpenWindowManager --set-hotkey nudgeLeft 'ctrl+option+comma'
.build/release/OpenWindowManager --set-hotkey leftHalf 'ctrl+option+h'
.build/release/OpenWindowManager --set-hotkey moveSpaceLeft 'ctrl+option+cmd+left'

# Restore every hotkey to the factory default
.build/release/OpenWindowManager --reset-hotkeys
```

Shortcut form is `modifier+modifier+key`:

- **Modifiers:** `ctrl`, `option`, `cmd`, `shift` (also `⌃` `⌥` `⌘` `⇧`)
- **Keys:** `a`–`z`, `0`–`9`, `left` `right` `up` `down`, `return`, `space`, `[` `]`, `,` / `comma`, `.` / `period`, `f1`–`f20`

`--list-hotkeys` prints the action names to use with `--set-hotkey` (`leftHalf`, `stretch`, `nudgeLeft`, …). Hyphenated names like `nudge-left` also work.

A shortcut cannot be bound to two actions at once. Rebind the other action first.

Restart OpenWindowManager after changing hotkeys. If the Launch Agent is loaded:

```bash
launchctl kickstart -k "gui/$(id -u)/com.openwindowmanager"
```

## Auto-start at login (no Terminal, no GUI)

Install a per-user Launch Agent. It builds a release `.app` at `~/Applications/OpenWindowManager.app` (no Dock icon) and starts it at login via `launchd`. `~/.local/bin/OpenWindowManager` is a symlink for the CLI.

```bash
./scripts/install-launch-agent.sh
```

Then enable **Accessibility** for **OpenWindowManager.app** (not Terminal). The installer opens that Settings pane and waits for you to press Enter after the toggle is on.

Reinstalling replaces the app, which invalidates the previous Accessibility grant even if the toggle still looks on. The installer resets that grant and asks you to add the app again.

| Action | Command |
|--------|---------|
| Uninstall agent | `./scripts/uninstall-launch-agent.sh` |
| Uninstall + delete app | `./scripts/uninstall-launch-agent.sh --remove-binary` |
| Status | `launchctl print gui/$(id -u)/com.openwindowmanager` |
| Logs | `tail -f ~/Library/Logs/OpenWindowManager/openwindowmanager.err.log` |

After code changes, re-run `./scripts/install-launch-agent.sh` to rebuild, replace the app, and reload the agent.

Do **not** also run OpenWindowManager from Terminal while the agent is loaded (duplicate hotkey registration).

## Tests

Layout math and hotkey mapping can be verified without Accessibility:

```bash
# Works with Command Line Tools only (no XCTest required)
swift run OpenWindowManager --self-test

# If full Xcode is selected and licensed:
swift test
```

## How it works

- **Global hotkeys** via Carbon `RegisterEventHotKey` (system frameworks only).
- **Hotkey overrides** in `~/Library/Application Support/OpenWindowManager/hotkeys.json`.
- **Window frames** via the Accessibility API (`AXUIElement` position/size).
- **Spaces** via private CGS helpers (`CGSMoveWindowsToManagedSpace`, etc.). If Spaces cannot be changed (single desktop, API unavailable), the tool moves the window to the adjacent **monitor** instead.
- Runs as an **accessory** `NSApplication` — no Dock icon, no windows.

## Notes

- Some apps restrict resizing (e.g. fixed-size preference panels); those windows may not tile fully.
- Space movement relies on undocumented CGS symbols that can change in future macOS releases.
- Hotkeys are the only UI; remapping is done from the terminal (see **Change hotkeys**). No menu bar extra.
