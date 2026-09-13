import Foundation
import OpenWindowManagerLib

@main
@MainActor
enum EntryPoint {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())

        if args.contains("--self-test") {
            let failures = SelfTests.runAll()
            exit(failures == 0 ? 0 : 1)
        }

        if args.contains("--check-accessibility") {
            exit(WindowController.isAccessibilityTrusted(prompt: false) ? 0 : 1)
        }

        if args.contains("--help") || args.contains("-h") {
            print(usageText)
            exit(0)
        }

        if args.contains("--list-hotkeys") || args.contains("list-hotkeys") {
            print(HotKeyConfig.listText())
            exit(0)
        }

        if args.contains("--reset-hotkeys") || args.contains("reset-hotkeys") {
            do {
                let url = HotKeyConfig.defaultFileURL()
                let existed = FileManager.default.fileExists(atPath: url.path)
                try HotKeyConfig.reset()
                if existed {
                    print("Restored factory-default hotkeys.")
                    print(HotKeyConfig.restartHint())
                } else {
                    print("Already using factory-default hotkeys.")
                }
                exit(0)
            } catch {
                fputs("OpenWindowManager: \(error)\n", stderr)
                exit(1)
            }
        }

        if let setArgs = setHotKeyArguments(from: args) {
            guard setArgs.count >= 2 else {
                fputs(
                    "Usage: OpenWindowManager --set-hotkey <action> <shortcut>\n",
                    stderr
                )
                fputs("Example: OpenWindowManager --set-hotkey fill 'ctrl+option+space'\n", stderr)
                exit(1)
            }
            do {
                let action = try HotKeyConfig.setShortcut(
                    actionName: setArgs[0],
                    shortcut: setArgs[1]
                )
                let shortcut = try HotKeyShortcut.parse(setArgs[1])
                print("Saved \(action.configName) → \(shortcut.canonicalString)")
                print("Config: \(HotKeyConfig.defaultFileURL().path)")
                print(HotKeyConfig.restartHint())
                exit(0)
            } catch {
                fputs("OpenWindowManager: \(error)\n", stderr)
                exit(1)
            }
        }

        OpenWindowManagerApp.run()
    }

    private static func setHotKeyArguments(from args: [String]) -> [String]? {
        if let index = args.firstIndex(of: "--set-hotkey") ?? args.firstIndex(of: "set-hotkey") {
            return Array(args.suffix(from: index + 1))
        }
        return nil
    }

    private static let usageText = """
        OpenWindowManager — hotkey-only window manager for macOS

        Usage:
          OpenWindowManager
              Run in the background (hotkeys)
          OpenWindowManager --self-test
          OpenWindowManager --check-accessibility
          OpenWindowManager --list-hotkeys
          OpenWindowManager --set-hotkey <action> <shortcut>
          OpenWindowManager --reset-hotkeys
          OpenWindowManager --help

        Change a hotkey (quotes protect keys like [ , .):
          OpenWindowManager --set-hotkey fill 'ctrl+option+space'
          OpenWindowManager --set-hotkey stretch 'ctrl+option+p'
          OpenWindowManager --set-hotkey nudgeLeft 'ctrl+option+comma'
          OpenWindowManager --set-hotkey leftHalf 'ctrl+option+h'

        Shortcut form: modifier+modifier+key
          modifiers: ctrl, option, cmd, shift  (also ⌃ ⌥ ⌘ ⇧)
          keys: a–z, 0–9, left, right, up, down, return, space, [, ], comma, period, f1–f20

        List action names with --list-hotkeys. Restart after changing hotkeys.
        """
}
