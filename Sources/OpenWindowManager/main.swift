import Foundation
import OpenWindowManagerLib

@main
@MainActor
enum EntryPoint {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            let failures = SelfTests.runAll()
            exit(failures == 0 ? 0 : 1)
        }
        if CommandLine.arguments.contains("--help") || CommandLine.arguments.contains("-h") {
            print(
                """
                OpenWindowManager — hotkey-only window manager for macOS

                Usage:
                  OpenWindowManager            Run in the background (hotkeys)
                  OpenWindowManager --self-test
                  OpenWindowManager --help
                """
            )
            exit(0)
        }
        OpenWindowManagerApp.run()
    }
}
