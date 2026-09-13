import Carbon
import CoreGraphics
import Foundation

/// Identifier for a registered global hotkey action.
public enum HotKeyAction: UInt32, CaseIterable, Sendable {
    case leftHalf = 1
    case rightHalf
    case centerHalf
    case upperHalf
    case lowerHalf
    case leftThird
    case centerThird
    case rightThird
    case leftTwoThirds
    case centerTwoThirds
    case rightTwoThirds
    case quarter1
    case quarter2
    case quarter3
    case quarter4
    case fill
    case stretch
    case nudgeLeft
    case nudgeRight
    case nudgeFineLeft
    case nudgeFineRight
    case nudgeCoarseLeft
    case nudgeCoarseRight
    case moveSpaceLeft
    case moveSpaceRight

    public var placement: WindowPlacement? {
        switch self {
        case .leftHalf: return .leftHalf
        case .rightHalf: return .rightHalf
        case .centerHalf: return .centerHalf
        case .upperHalf: return .upperHalf
        case .lowerHalf: return .lowerHalf
        case .leftThird: return .leftThird
        case .centerThird: return .centerThird
        case .rightThird: return .rightThird
        case .leftTwoThirds: return .leftTwoThirds
        case .centerTwoThirds: return .centerTwoThirds
        case .rightTwoThirds: return .rightTwoThirds
        case .quarter1: return .quarter1
        case .quarter2: return .quarter2
        case .quarter3: return .quarter3
        case .quarter4: return .quarter4
        case .fill: return .fill
        case .stretch,
             .nudgeLeft, .nudgeRight,
             .nudgeFineLeft, .nudgeFineRight,
             .nudgeCoarseLeft, .nudgeCoarseRight,
             .moveSpaceLeft, .moveSpaceRight:
            return nil
        }
    }

    /// Direction (−1 left/up, +1 right/down) and pixel amount, if this is a nudge.
    public var nudge: (direction: Int, amount: CGFloat)? {
        switch self {
        case .nudgeLeft: return (-1, LayoutCalculator.nudgeDistance)
        case .nudgeRight: return (1, LayoutCalculator.nudgeDistance)
        case .nudgeFineLeft: return (-1, LayoutCalculator.nudgeFineDistance)
        case .nudgeFineRight: return (1, LayoutCalculator.nudgeFineDistance)
        case .nudgeCoarseLeft: return (-1, LayoutCalculator.nudgeCoarseDistance)
        case .nudgeCoarseRight: return (1, LayoutCalculator.nudgeCoarseDistance)
        default: return nil
        }
    }

    public var repeatsWhileHeld: Bool { nudge != nil }

    /// Stable name used on the command line and in the saved config file.
    public var configName: String { String(describing: self) }

    public var displayName: String {
        switch self {
        case .leftHalf: return "Left half"
        case .rightHalf: return "Right half"
        case .centerHalf: return "Center half (vertical on portrait)"
        case .upperHalf: return "Upper half"
        case .lowerHalf: return "Lower half"
        case .leftThird: return "Left third (top on portrait)"
        case .centerThird: return "Center third (middle on portrait)"
        case .rightThird: return "Right third (bottom on portrait)"
        case .leftTwoThirds: return "Left two-thirds (top on portrait)"
        case .centerTwoThirds: return "Center two-thirds (middle on portrait)"
        case .rightTwoThirds: return "Right two-thirds (bottom on portrait)"
        case .quarter1: return "Quarter 1"
        case .quarter2: return "Quarter 2"
        case .quarter3: return "Quarter 3"
        case .quarter4: return "Quarter 4"
        case .fill: return "Fill screen"
        case .stretch: return "Stretch to fill height (width on portrait)"
        case .nudgeLeft: return "Nudge 20px left (up on portrait); hold to repeat"
        case .nudgeRight: return "Nudge 20px right (down on portrait); hold to repeat"
        case .nudgeFineLeft: return "Nudge 1px left (up on portrait); hold to repeat"
        case .nudgeFineRight: return "Nudge 1px right (down on portrait); hold to repeat"
        case .nudgeCoarseLeft: return "Nudge 50px left (up on portrait); hold to repeat"
        case .nudgeCoarseRight: return "Nudge 50px right (down on portrait); hold to repeat"
        case .moveSpaceLeft: return "Previous display / Space"
        case .moveSpaceRight: return "Next display / Space"
        }
    }

    public static func parseConfigName(_ raw: String) -> HotKeyAction? {
        let folded = raw.lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return allCases.first { $0.configName.lowercased() == folded }
    }
}

/// Carbon-based global hotkey registrar. No third-party dependencies.
public final class HotKeyManager: NSObject {
    public typealias Handler = (HotKeyAction) -> Void

    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var handlerRef: EventHandlerRef?
    private let handler: Handler
    private var registeredBindings: [HotKeyAction: Binding] = [:]
    private var repeatingAction: HotKeyAction?
    private var repeatTimer: Timer?

    /// FourCharCode signature for our hotkeys.
    private static let signature: OSType = 0x4F574D31 // 'OWM1'

    public init(handler: @escaping Handler) {
        self.handler = handler
        super.init()
    }

    deinit {
        unregisterAll()
    }

    /// Register every built-in hotkey and install the Carbon event handler.
    public func registerAll() throws {
        var eventTypes = [
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            ),
            EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyReleased)
            )
        ]

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                return manager.handle(event: event)
            },
            2,
            &eventTypes,
            userData,
            &handlerRef
        )
        guard status == noErr else {
            throw HotKeyError.installHandlerFailed(status)
        }

        registeredBindings.removeAll()
        for binding in HotKeyConfig.resolvedBindings() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: binding.action.rawValue)
            let result = RegisterEventHotKey(
                binding.keyCode,
                binding.modifiers,
                id,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if result != noErr {
                throw HotKeyError.registerFailed(binding.action, result)
            }
            hotKeyRefs.append(ref)
            registeredBindings[binding.action] = binding
        }
    }

    public func unregisterAll() {
        stopRepeat()
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        hotKeyRefs.removeAll()
        registeredBindings.removeAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    private func handle(event: EventRef?) -> OSStatus {
        guard let event else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr, hotKeyID.signature == Self.signature,
              let action = HotKeyAction(rawValue: hotKeyID.id)
        else {
            return OSStatus(eventNotHandledErr)
        }

        let kind = GetEventKind(event)
        if kind == UInt32(kEventHotKeyReleased) {
            if repeatingAction == action {
                stopRepeat()
            }
            return noErr
        }

        stopRepeat()
        handler(action)
        if action.repeatsWhileHeld {
            startRepeat(action)
        }
        return noErr
    }

    // MARK: - Hold-to-repeat (nudge keys)

    /// Pause after the first nudge, then fire at this interval while held.
    private static let repeatDelay: TimeInterval = 0.22
    private static let repeatInterval: TimeInterval = 0.035

    private func startRepeat(_ action: HotKeyAction) {
        repeatingAction = action
        let timer = Timer(
            timeInterval: Self.repeatDelay,
            target: self,
            selector: #selector(repeatDelayElapsed),
            userInfo: nil,
            repeats: false
        )
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer = timer
    }

    @objc private func repeatDelayElapsed() {
        fireRepeatIfHeld()
        guard repeatingAction != nil else { return }
        let timer = Timer(
            timeInterval: Self.repeatInterval,
            target: self,
            selector: #selector(repeatTick),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(timer, forMode: .common)
        repeatTimer?.invalidate()
        repeatTimer = timer
    }

    @objc private func repeatTick() {
        fireRepeatIfHeld()
    }

    private func fireRepeatIfHeld() {
        guard let action = repeatingAction, isChordStillHeld(action) else {
            stopRepeat()
            return
        }
        handler(action)
    }

    private func isChordStillHeld(_ action: HotKeyAction) -> Bool {
        guard let binding = registeredBindings[action] else { return false }
        let keyDown = CGEventSource.keyState(
            .combinedSessionState,
            key: CGKeyCode(binding.keyCode)
        )
        guard keyDown else { return false }
        return currentCarbonModifiers() == binding.modifiers
    }

    private func currentCarbonModifiers() -> UInt32 {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        var mods: UInt32 = 0
        if flags.contains(.maskControl) { mods |= UInt32(controlKey) }
        if flags.contains(.maskAlternate) { mods |= UInt32(optionKey) }
        if flags.contains(.maskShift) { mods |= UInt32(shiftKey) }
        if flags.contains(.maskCommand) { mods |= UInt32(cmdKey) }
        return mods
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
        repeatingAction = nil
    }

    // MARK: - Binding table

    public struct Binding: Equatable, Sendable {
        public let action: HotKeyAction
        public let keyCode: UInt32
        public let modifiers: UInt32

        public init(action: HotKeyAction, keyCode: UInt32, modifiers: UInt32) {
            self.action = action
            self.keyCode = keyCode
            self.modifiers = modifiers
        }

        public var shortcut: HotKeyShortcut {
            HotKeyShortcut(keyCode: keyCode, modifiers: modifiers)
        }
    }

    /// control + option  (+ command / shift for Space moves and nudge variants)
    private static let ctrlOpt = UInt32(controlKey | optionKey)
    private static let ctrlOptCmd = UInt32(controlKey | optionKey | cmdKey)
    private static let ctrlOptShift = UInt32(controlKey | optionKey | shiftKey)

    /// Virtual key codes (Carbon HIToolbox).
    public static let defaultBindings: [Binding] = [
        // Halves
        Binding(action: .leftHalf, keyCode: UInt32(kVK_LeftArrow), modifiers: ctrlOpt),
        Binding(action: .rightHalf, keyCode: UInt32(kVK_RightArrow), modifiers: ctrlOpt),
        Binding(action: .centerHalf, keyCode: UInt32(kVK_ANSI_Z), modifiers: ctrlOpt),
        Binding(action: .upperHalf, keyCode: UInt32(kVK_UpArrow), modifiers: ctrlOpt),
        Binding(action: .lowerHalf, keyCode: UInt32(kVK_DownArrow), modifiers: ctrlOpt),
        // Thirds
        Binding(action: .leftThird, keyCode: UInt32(kVK_ANSI_D), modifiers: ctrlOpt),
        Binding(action: .centerThird, keyCode: UInt32(kVK_ANSI_F), modifiers: ctrlOpt),
        Binding(action: .rightThird, keyCode: UInt32(kVK_ANSI_G), modifiers: ctrlOpt),
        // Two-thirds
        Binding(action: .leftTwoThirds, keyCode: UInt32(kVK_ANSI_E), modifiers: ctrlOpt),
        Binding(action: .centerTwoThirds, keyCode: UInt32(kVK_ANSI_R), modifiers: ctrlOpt),
        Binding(action: .rightTwoThirds, keyCode: UInt32(kVK_ANSI_T), modifiers: ctrlOpt),
        // Quarters H J K L
        Binding(action: .quarter1, keyCode: UInt32(kVK_ANSI_H), modifiers: ctrlOpt),
        Binding(action: .quarter2, keyCode: UInt32(kVK_ANSI_J), modifiers: ctrlOpt),
        Binding(action: .quarter3, keyCode: UInt32(kVK_ANSI_K), modifiers: ctrlOpt),
        Binding(action: .quarter4, keyCode: UInt32(kVK_ANSI_L), modifiers: ctrlOpt),
        // Fill
        Binding(action: .fill, keyCode: UInt32(kVK_Return), modifiers: ctrlOpt),
        // Stretch along the short axis; nudge without resizing
        Binding(action: .stretch, keyCode: UInt32(kVK_ANSI_LeftBracket), modifiers: ctrlOpt),
        Binding(action: .nudgeLeft, keyCode: UInt32(kVK_ANSI_Comma), modifiers: ctrlOpt),
        Binding(action: .nudgeRight, keyCode: UInt32(kVK_ANSI_Period), modifiers: ctrlOpt),
        Binding(action: .nudgeFineLeft, keyCode: UInt32(kVK_ANSI_Comma), modifiers: ctrlOptCmd),
        Binding(action: .nudgeFineRight, keyCode: UInt32(kVK_ANSI_Period), modifiers: ctrlOptCmd),
        Binding(action: .nudgeCoarseLeft, keyCode: UInt32(kVK_ANSI_Comma), modifiers: ctrlOptShift),
        Binding(action: .nudgeCoarseRight, keyCode: UInt32(kVK_ANSI_Period), modifiers: ctrlOptShift),
        // Move Space / display
        Binding(action: .moveSpaceLeft, keyCode: UInt32(kVK_LeftArrow), modifiers: ctrlOptCmd),
        Binding(action: .moveSpaceRight, keyCode: UInt32(kVK_RightArrow), modifiers: ctrlOptCmd)
    ]
}

public enum HotKeyError: Error, CustomStringConvertible {
    case installHandlerFailed(OSStatus)
    case registerFailed(HotKeyAction, OSStatus)

    public var description: String {
        switch self {
        case .installHandlerFailed(let status):
            return "Failed to install hotkey event handler (OSStatus \(status))."
        case .registerFailed(let action, let status):
            return "Failed to register hotkey for \(action) (OSStatus \(status))."
        }
    }
}
