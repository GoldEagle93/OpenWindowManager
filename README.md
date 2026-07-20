# OpenWindowManager

A minimal hotkey-only window manager for **macOS Tahoe (26)** and later. Pure Swift — no third-party dependencies, no GUI.

## Features

### Resize focused window (`⌃⌥`)

| Shortcut | Action |
|----------|--------|
| `⌃⌥←` | Left half |
| `⌃⌥→` | Right half |
| `⌃⌥Z` | Center half |
| `⌃⌥↑` | Upper half |
| `⌃⌥↓` | Lower half |
| `⌃⌥D` | Left third |
| `⌃⌥F` | Center third |
| `⌃⌥G` | Right third |
| `⌃⌥E` | Left two-thirds |
| `⌃⌥R` | Center two-thirds |
| `⌃⌥T` | Right two-thirds |
| `⌃⌥H` `J` `K` `L` | Quarters left → right |
| `⌃⌥⏎` | Fill screen |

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
