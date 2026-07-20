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

A display is treated as **portrait** when its usable height is greater than its width.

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

Enable the binary (or Terminal / your shell if you launch via `swift run`). Then restart the process.

Quit with `Control+C`.

## Auto-start at login (no Terminal, no GUI)

Install a per-user Launch Agent. It copies a release build to `~/.local/bin/OpenWindowManager` and starts it at login via `launchd`.

```bash
./scripts/install-launch-agent.sh
```

Then enable **Accessibility** for `~/.local/bin/OpenWindowManager` (not Terminal).

| Action | Command |
|--------|---------|
| Uninstall agent | `./scripts/uninstall-launch-agent.sh` |
| Uninstall + delete binary | `./scripts/uninstall-launch-agent.sh --remove-binary` |
| Status | `launchctl print gui/$(id -u)/com.openwindowmanager` |
| Logs | `tail -f ~/Library/Logs/OpenWindowManager/openwindowmanager.err.log` |

After code changes, re-run `./scripts/install-launch-agent.sh` to rebuild, replace the binary, and reload the agent.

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
- **Window frames** via the Accessibility API (`AXUIElement` position/size).
- **Spaces** via private CGS helpers (`CGSMoveWindowsToManagedSpace`, etc.). If Spaces cannot be changed (single desktop, API unavailable), the tool moves the window to the adjacent **monitor** instead.
- Runs as an **accessory** `NSApplication` — no Dock icon, no windows.

## Notes

- Some apps restrict resizing (e.g. fixed-size preference panels); those windows may not tile fully.
- Space movement relies on undocumented CGS symbols that can change in future macOS releases.
- No configuration file and no menu bar UI by design.
