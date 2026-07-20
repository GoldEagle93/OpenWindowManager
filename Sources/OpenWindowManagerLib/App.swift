import AppKit
import Foundation

/// Headless app runner: accessory activation policy, hotkeys only, no windows.
public enum OpenWindowManagerApp {
    @MainActor
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let windows = WindowController()

        if !WindowController.isAccessibilityTrusted(prompt: true) {
            fputs(
                """
                OpenWindowManager needs Accessibility permission.
                System Settings → Privacy & Security → Accessibility → enable this app (or Terminal if launching from there).
                Re-run after granting access.

                """,
                stderr
            )
        }

        let hotKeys = HotKeyManager { action in
            do {
                switch action {
                case .moveSpaceLeft:
                    try windows.moveToAdjacentSpace(direction: -1)
                case .moveSpaceRight:
                    try windows.moveToAdjacentSpace(direction: 1)
                default:
                    if let placement = action.placement {
                        try windows.apply(placement)
                    }
                }
            } catch {
                fputs("OpenWindowManager: \(error)\n", stderr)
            }
        }

        do {
            try hotKeys.registerAll()
        } catch {
            fputs("OpenWindowManager: \(error)\n", stderr)
            exit(1)
        }

        print("OpenWindowManager is running (hotkeys only, no UI).")
        print("Quit with Control+C.")
        printHotKeyHelp()

        signal(SIGINT) { _ in
            fputs("\nOpenWindowManager stopped.\n", stderr)
            exit(0)
        }

        app.run()
    }

    private static func printHotKeyHelp() {
        let lines = [
            "",
            "Resize (⌃⌥):",
            "  ← / →     left / right half",
            "  ↑ / ↓     upper / lower half",
            "  Z         center half",
            "  D / F / G left / center / right third",
            "  E / R / T left / center / right two-thirds",
            "  H J K L   quarters (left → right)",
            "  Enter     fill screen",
            "",
            "Move display / Space (⌃⌥⌘):",
            "  ← / →     adjacent monitor (or adjacent Space on a single display)",
            ""
        ]
        print(lines.joined(separator: "\n"))
    }
}
