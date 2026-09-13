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
            let target = accessibilityTargetDescription()
            fputs(
                """
                OpenWindowManager needs Accessibility permission.
                System Settings → Privacy & Security → Accessibility
                  → remove any stale OpenWindowManager / Terminal entries
                  → enable \(target)
                Then restart this process. The Launch Agent:
                  launchctl kickstart -k "gui/$(id -u)/com.openwindowmanager"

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
                case .stretch:
                    try windows.stretch()
                default:
                    if let nudge = action.nudge {
                        try windows.nudge(direction: nudge.direction, amount: nudge.amount)
                    } else if let placement = action.placement {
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

    public static func accessibilityTargetDescription() -> String {
        let bundle = Bundle.main
        if bundle.bundleURL.pathExtension == "app" {
            return bundle.bundleURL.path
        }
        if let executable = bundle.executablePath {
            return executable
        }
        return CommandLine.arguments[0]
    }

    private static func printHotKeyHelp() {
        print("")
        print(HotKeyConfig.listText())
        print("")
        print("Change hotkeys: OpenWindowManager --set-hotkey <action> '<shortcut>'")
        print("")
    }
}
