import Carbon
import Foundation

/// A parsed global-hotkey chord: Carbon virtual key code + modifier flags.
public struct HotKeyShortcut: Equatable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Self.modifierMask
    }

    /// Canonical form used in the config file and CLI, e.g. `ctrl+option+[`.
    public var canonicalString: String {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("ctrl") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("option") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("shift") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("cmd") }
        parts.append(KeyTable.preferredName(for: keyCode))
        return parts.joined(separator: "+")
    }

    public static func parse(_ raw: String) throws -> HotKeyShortcut {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw HotKeyConfigError.invalidShortcut(raw, "shortcut is empty")
        }

        var remainder = trimmed
        var modifiers: UInt32 = 0

        func consumeSymbol(_ symbol: Character, _ flag: Int) {
            if remainder.contains(symbol) {
                modifiers |= UInt32(flag)
                remainder.removeAll { $0 == symbol }
            }
        }
        consumeSymbol("⌃", controlKey)
        consumeSymbol("⌥", optionKey)
        consumeSymbol("⇧", shiftKey)
        consumeSymbol("⌘", cmdKey)

        let compact = remainder.replacingOccurrences(of: " ", with: "")
        let tokens = compact.split(separator: "+", omittingEmptySubsequences: true)
            .map { $0.lowercased() }

        var keyToken: String?
        for token in tokens {
            if let flag = KeyTable.modifierFlag(for: token) {
                modifiers |= flag
                continue
            }
            if keyToken != nil {
                throw HotKeyConfigError.invalidShortcut(
                    raw,
                    "expected one key, extra token '\(token)'"
                )
            }
            keyToken = token
        }

        guard let keyToken else {
            throw HotKeyConfigError.invalidShortcut(raw, "missing key (example: ctrl+option+left)")
        }
        guard let keyCode = KeyTable.keyCode(for: keyToken) else {
            throw HotKeyConfigError.invalidShortcut(raw, "unknown key '\(keyToken)'")
        }
        guard modifiers != 0 else {
            throw HotKeyConfigError.invalidShortcut(
                raw,
                "add at least one modifier (ctrl, option, cmd, shift)"
            )
        }

        return HotKeyShortcut(keyCode: keyCode, modifiers: modifiers)
    }

    private static let modifierMask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
}

/// Load, save, and resolve user hotkey overrides.
///
/// Overrides live at `~/Library/Application Support/OpenWindowManager/hotkeys.json`.
/// Missing or unreadable files fall back to `HotKeyManager.defaultBindings`.
public enum HotKeyConfig {
    public static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first
            ?? URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("OpenWindowManager", isDirectory: true)
    }

    public static func defaultFileURL() -> URL {
        defaultDirectoryURL().appendingPathComponent("hotkeys.json")
    }

    public static func resolvedBindings(fileURL: URL = defaultFileURL()) -> [HotKeyManager.Binding] {
        let overrides = (try? loadOverrides(from: fileURL)) ?? [:]
        return HotKeyManager.defaultBindings.map { binding in
            guard let shortcut = overrides[binding.action] else { return binding }
            return HotKeyManager.Binding(
                action: binding.action,
                keyCode: shortcut.keyCode,
                modifiers: shortcut.modifiers
            )
        }
    }

    public static func listText(fileURL: URL = defaultFileURL()) -> String {
        let bindings = resolvedBindings(fileURL: fileURL)
        let overrides = (try? loadOverrides(from: fileURL)) ?? [:]
        let actionWidth = max(6, bindings.map(\.action.configName.count).max() ?? 6)
        let shortcutWidth = max(
            8,
            bindings.map { $0.shortcut.canonicalString.count }.max() ?? 8
        )

        var lines: [String] = []
        lines.append(
            "  "
                + pad("Action", actionWidth)
                + "  "
                + pad("Shortcut", shortcutWidth)
                + "  Description"
        )
        lines.append(
            "  "
                + String(repeating: "-", count: actionWidth)
                + "  "
                + String(repeating: "-", count: shortcutWidth)
                + "  "
                + String(repeating: "-", count: 12)
        )

        for binding in bindings {
            let mark = overrides[binding.action] == nil ? "  " : "* "
            let action = pad(binding.action.configName, actionWidth)
            let shortcut = pad(binding.shortcut.canonicalString, shortcutWidth)
            lines.append("\(mark)\(action)  \(shortcut)  \(binding.action.displayName)")
        }

        if !overrides.isEmpty {
            lines.append("")
            lines.append("* customized (not the factory default)")
        }
        lines.append("")
        lines.append("Config file: \(fileURL.path)")
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            lines.append("No overrides saved — using factory defaults.")
        }
        return lines.joined(separator: "\n")
    }

    /// Save one action's shortcut. Stores only values that differ from the defaults.
    @discardableResult
    public static func setShortcut(
        actionName: String,
        shortcut: String,
        fileURL: URL = defaultFileURL()
    ) throws -> HotKeyAction {
        guard let action = HotKeyAction.parseConfigName(actionName) else {
            let known = HotKeyAction.allCases.map(\.configName).joined(separator: ", ")
            throw HotKeyConfigError.unknownAction(actionName, known: known)
        }
        let parsed = try HotKeyShortcut.parse(shortcut)

        for binding in resolvedBindings(fileURL: fileURL) where binding.action != action {
            if binding.keyCode == parsed.keyCode && binding.modifiers == parsed.modifiers {
                throw HotKeyConfigError.conflict(
                    action: action,
                    existing: binding.action,
                    shortcut: parsed.canonicalString
                )
            }
        }

        var overrides = (try? loadOverrides(from: fileURL)) ?? [:]
        let defaultBinding = HotKeyManager.defaultBindings.first { $0.action == action }
        if let defaultBinding,
           defaultBinding.keyCode == parsed.keyCode,
           defaultBinding.modifiers == parsed.modifiers {
            overrides.removeValue(forKey: action)
        } else {
            overrides[action] = parsed
        }

        try saveOverrides(overrides, to: fileURL)
        return action
    }

    public static func reset(fileURL: URL = defaultFileURL()) throws {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    public static func restartHint() -> String {
        """
        Restart OpenWindowManager for this to take effect.
        If the Launch Agent is loaded:
          launchctl kickstart -k "gui/$(id -u)/com.openwindowmanager"
        """
    }

    // MARK: - Persistence

    static func loadOverrides(from fileURL: URL) throws -> [HotKeyAction: HotKeyShortcut] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [:] }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw HotKeyConfigError.readFailed(error.localizedDescription)
        }
        if data.isEmpty { return [:] }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw HotKeyConfigError.readFailed("invalid JSON (\(error.localizedDescription))")
        }
        guard let dictionary = object as? [String: String] else {
            throw HotKeyConfigError.readFailed("expected a JSON object of action → shortcut strings")
        }

        var overrides: [HotKeyAction: HotKeyShortcut] = [:]
        for (name, shortcut) in dictionary {
            guard let action = HotKeyAction.parseConfigName(name) else {
                fputs("OpenWindowManager: ignoring unknown hotkey action '\(name)'.\n", stderr)
                continue
            }
            do {
                overrides[action] = try HotKeyShortcut.parse(shortcut)
            } catch {
                fputs("OpenWindowManager: ignoring invalid shortcut for \(name): \(error)\n", stderr)
            }
        }
        return overrides
    }

    static func saveOverrides(
        _ overrides: [HotKeyAction: HotKeyShortcut],
        to fileURL: URL
    ) throws {
        if overrides.isEmpty {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            return
        }

        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var payload: [String: String] = [:]
        for (action, shortcut) in overrides {
            payload[action.configName] = shortcut.canonicalString
        }
        let data = try JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        )
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw HotKeyConfigError.writeFailed(error.localizedDescription)
        }
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        if text.count >= width { return text }
        return text + String(repeating: " ", count: width - text.count)
    }
}

public enum HotKeyConfigError: Error, Equatable, CustomStringConvertible {
    case unknownAction(String, known: String)
    case invalidShortcut(String, String)
    case conflict(action: HotKeyAction, existing: HotKeyAction, shortcut: String)
    case readFailed(String)
    case writeFailed(String)

    public var description: String {
        switch self {
        case .unknownAction(let name, let known):
            return "Unknown action '\(name)'. Known actions: \(known)."
        case .invalidShortcut(let raw, let reason):
            return "Invalid shortcut '\(raw)': \(reason)."
        case .conflict(_, let existing, let shortcut):
            return "\(shortcut) is already bound to \(existing.configName). Rebind that action first."
        case .readFailed(let detail):
            return "Could not read hotkey config: \(detail)."
        case .writeFailed(let detail):
            return "Could not save hotkey config: \(detail)."
        }
    }
}

// MARK: - Key names

private enum KeyTable {
    static func modifierFlag(for token: String) -> UInt32? {
        switch token {
        case "ctrl", "control", "ctl":
            return UInt32(controlKey)
        case "opt", "option", "alt":
            return UInt32(optionKey)
        case "shift":
            return UInt32(shiftKey)
        case "cmd", "command", "meta":
            return UInt32(cmdKey)
        default:
            return nil
        }
    }

    static func keyCode(for token: String) -> UInt32? {
        var folded = token.lowercased()
        if folded.count > 1 {
            folded = folded.replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: "_", with: "")
        }
        return codesByName[folded]
    }

    static func preferredName(for keyCode: UInt32) -> String {
        namesByCode[keyCode] ?? "key(\(keyCode))"
    }

    private static let namesByCode: [UInt32: String] = {
        var map: [UInt32: String] = [:]
        for spec in specs {
            map[spec.code] = spec.preferred
        }
        return map
    }()

    private static let codesByName: [String: UInt32] = {
        var map: [String: UInt32] = [:]
        for spec in specs {
            map[spec.preferred.lowercased()] = spec.code
            for alias in spec.aliases {
                map[alias.lowercased()] = spec.code
            }
        }
        return map
    }()

    private struct Spec {
        let code: UInt32
        let preferred: String
        let aliases: [String]
    }

    /// Carbon virtual key codes (HIToolbox/Events.h).
    private static let specs: [Spec] = {
        var list: [Spec] = [
            Spec(code: 0x00, preferred: "a", aliases: []),
            Spec(code: 0x01, preferred: "s", aliases: []),
            Spec(code: 0x02, preferred: "d", aliases: []),
            Spec(code: 0x03, preferred: "f", aliases: []),
            Spec(code: 0x04, preferred: "h", aliases: []),
            Spec(code: 0x05, preferred: "g", aliases: []),
            Spec(code: 0x06, preferred: "z", aliases: []),
            Spec(code: 0x07, preferred: "x", aliases: []),
            Spec(code: 0x08, preferred: "c", aliases: []),
            Spec(code: 0x09, preferred: "v", aliases: []),
            Spec(code: 0x0B, preferred: "b", aliases: []),
            Spec(code: 0x0C, preferred: "q", aliases: []),
            Spec(code: 0x0D, preferred: "w", aliases: []),
            Spec(code: 0x0E, preferred: "e", aliases: []),
            Spec(code: 0x0F, preferred: "r", aliases: []),
            Spec(code: 0x10, preferred: "y", aliases: []),
            Spec(code: 0x11, preferred: "t", aliases: []),
            Spec(code: 0x12, preferred: "1", aliases: []),
            Spec(code: 0x13, preferred: "2", aliases: []),
            Spec(code: 0x14, preferred: "3", aliases: []),
            Spec(code: 0x15, preferred: "4", aliases: []),
            Spec(code: 0x16, preferred: "6", aliases: []),
            Spec(code: 0x17, preferred: "5", aliases: []),
            Spec(code: 0x18, preferred: "=", aliases: ["equal", "equals"]),
            Spec(code: 0x19, preferred: "9", aliases: []),
            Spec(code: 0x1A, preferred: "7", aliases: []),
            Spec(code: 0x1B, preferred: "-", aliases: ["minus"]),
            Spec(code: 0x1C, preferred: "8", aliases: []),
            Spec(code: 0x1D, preferred: "0", aliases: []),
            Spec(code: 0x1E, preferred: "]", aliases: ["rightbracket", "rbracket"]),
            Spec(code: 0x1F, preferred: "o", aliases: []),
            Spec(code: 0x20, preferred: "u", aliases: []),
            Spec(code: 0x21, preferred: "[", aliases: ["leftbracket", "lbracket"]),
            Spec(code: 0x22, preferred: "i", aliases: []),
            Spec(code: 0x23, preferred: "p", aliases: []),
            Spec(code: 0x24, preferred: "return", aliases: ["enter", "⏎"]),
            Spec(code: 0x25, preferred: "l", aliases: []),
            Spec(code: 0x26, preferred: "j", aliases: []),
            Spec(code: 0x27, preferred: "quote", aliases: ["'", "apostrophe"]),
            Spec(code: 0x28, preferred: "k", aliases: []),
            Spec(code: 0x29, preferred: ";", aliases: ["semicolon"]),
            Spec(code: 0x2A, preferred: "backslash", aliases: ["\\"]),
            Spec(code: 0x2B, preferred: ",", aliases: ["comma"]),
            Spec(code: 0x2C, preferred: "/", aliases: ["slash"]),
            Spec(code: 0x2D, preferred: "n", aliases: []),
            Spec(code: 0x2E, preferred: "m", aliases: []),
            Spec(code: 0x2F, preferred: ".", aliases: ["period", "dot"]),
            Spec(code: 0x30, preferred: "tab", aliases: []),
            Spec(code: 0x31, preferred: "space", aliases: ["spacebar"]),
            Spec(code: 0x32, preferred: "grave", aliases: ["`", "backtick"]),
            Spec(code: 0x33, preferred: "delete", aliases: ["backspace"]),
            Spec(code: 0x35, preferred: "escape", aliases: ["esc"]),
            Spec(code: 0x7A, preferred: "f1", aliases: []),
            Spec(code: 0x78, preferred: "f2", aliases: []),
            Spec(code: 0x63, preferred: "f3", aliases: []),
            Spec(code: 0x76, preferred: "f4", aliases: []),
            Spec(code: 0x60, preferred: "f5", aliases: []),
            Spec(code: 0x61, preferred: "f6", aliases: []),
            Spec(code: 0x62, preferred: "f7", aliases: []),
            Spec(code: 0x64, preferred: "f8", aliases: []),
            Spec(code: 0x65, preferred: "f9", aliases: []),
            Spec(code: 0x6D, preferred: "f10", aliases: []),
            Spec(code: 0x67, preferred: "f11", aliases: []),
            Spec(code: 0x6F, preferred: "f12", aliases: []),
            Spec(code: 0x69, preferred: "f13", aliases: []),
            Spec(code: 0x6B, preferred: "f14", aliases: []),
            Spec(code: 0x71, preferred: "f15", aliases: []),
            Spec(code: 0x6A, preferred: "f16", aliases: []),
            Spec(code: 0x40, preferred: "f17", aliases: []),
            Spec(code: 0x4F, preferred: "f18", aliases: []),
            Spec(code: 0x50, preferred: "f19", aliases: []),
            Spec(code: 0x5A, preferred: "f20", aliases: []),
            Spec(code: 0x72, preferred: "help", aliases: []),
            Spec(code: 0x73, preferred: "home", aliases: []),
            Spec(code: 0x74, preferred: "pageup", aliases: ["pgup"]),
            Spec(code: 0x75, preferred: "forwarddelete", aliases: ["fwddelete"]),
            Spec(code: 0x77, preferred: "end", aliases: []),
            Spec(code: 0x79, preferred: "pagedown", aliases: ["pgdn"]),
            Spec(code: 0x7B, preferred: "left", aliases: ["leftarrow", "arrowleft", "←"]),
            Spec(code: 0x7C, preferred: "right", aliases: ["rightarrow", "arrowright", "→"]),
            Spec(code: 0x7D, preferred: "down", aliases: ["downarrow", "arrowdown", "↓"]),
            Spec(code: 0x7E, preferred: "up", aliases: ["uparrow", "arrowup", "↑"])
        ]
        return list
    }()
}
