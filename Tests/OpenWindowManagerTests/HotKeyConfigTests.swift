import XCTest
@testable import OpenWindowManagerLib

final class HotKeyConfigTests: XCTestCase {
    private let ctrlOpt = UInt32((1 << 12) | (1 << 11))
    private let ctrlOptCmd = UInt32((1 << 12) | (1 << 11) | (1 << 8))

    func testParseDefaultChords() throws {
        XCTAssertEqual(
            try HotKeyShortcut.parse("ctrl+option+["),
            HotKeyShortcut(keyCode: 33, modifiers: ctrlOpt)
        )
        XCTAssertEqual(
            try HotKeyShortcut.parse("ctrl+option+,"),
            HotKeyShortcut(keyCode: 43, modifiers: ctrlOpt)
        )
        XCTAssertEqual(
            try HotKeyShortcut.parse("ctrl+option+."),
            HotKeyShortcut(keyCode: 47, modifiers: ctrlOpt)
        )
        XCTAssertEqual(
            try HotKeyShortcut.parse("⌃⌥⌘→"),
            HotKeyShortcut(keyCode: 124, modifiers: ctrlOptCmd)
        )
    }

    func testRoundtripDefaultBindings() throws {
        for binding in HotKeyManager.defaultBindings {
            let parsed = try HotKeyShortcut.parse(binding.shortcut.canonicalString)
            XCTAssertEqual(parsed.keyCode, binding.keyCode, binding.action.configName)
            XCTAssertEqual(parsed.modifiers, binding.modifiers, binding.action.configName)
        }
    }

    func testRejectsShortcutWithoutModifier() {
        XCTAssertThrowsError(try HotKeyShortcut.parse("left"))
    }

    func testSetShortcutPersistsAndDetectsConflicts() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("owm-test-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("hotkeys.json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        try HotKeyConfig.setShortcut(
            actionName: "fill",
            shortcut: "ctrl+option+space",
            fileURL: file
        )

        let rebound = HotKeyConfig.resolvedBindings(fileURL: file)
        XCTAssertEqual(
            rebound.first { $0.action == .fill }?.keyCode,
            49
        )
        XCTAssertEqual(
            rebound.first { $0.action == .leftHalf }?.keyCode,
            123
        )

        XCTAssertThrowsError(
            try HotKeyConfig.setShortcut(
                actionName: "stretch",
                shortcut: "ctrl+option+space",
                fileURL: file
            )
        ) { error in
            guard case HotKeyConfigError.conflict = error else {
                return XCTFail("expected conflict, got \(error)")
            }
        }

        try HotKeyConfig.setShortcut(
            actionName: "fill",
            shortcut: "ctrl+option+return",
            fileURL: file
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
