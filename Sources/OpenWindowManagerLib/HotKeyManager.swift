import Carbon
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
        case .moveSpaceLeft, .moveSpaceRight: return nil
        }
    }
}

/// Carbon-based global hotkey registrar. No third-party dependencies.
public final class HotKeyManager {
    public typealias Handler = (HotKeyAction) -> Void

    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var handlerRef: EventHandlerRef?
    private let handler: Handler

    /// FourCharCode signature for our hotkeys.
    private static let signature: OSType = 0x4F574D31 // 'OWM1'

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    deinit {
        unregisterAll()
    }

    /// Register every built-in hotkey and install the Carbon event handler.
    public func registerAll() throws {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                return manager.handle(event: event)
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )
        guard status == noErr else {
            throw HotKeyError.installHandlerFailed(status)
        }

        for binding in Self.bindings {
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
        }
    }

    public func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        hotKeyRefs.removeAll()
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
        handler(action)
        return noErr
    }

    // MARK: - Binding table

    struct Binding {
        let action: HotKeyAction
        let keyCode: UInt32
        let modifiers: UInt32
    }

    /// control + option  (+ command for Space moves)
    private static let ctrlOpt = UInt32(controlKey | optionKey)
    private static let ctrlOptCmd = UInt32(controlKey | optionKey | cmdKey)

    /// Virtual key codes (Carbon HIToolbox).
    static let bindings: [Binding] = [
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
