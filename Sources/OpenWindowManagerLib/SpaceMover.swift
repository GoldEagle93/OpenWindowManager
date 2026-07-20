import AppKit
import CoreGraphics
import Foundation

/// Moves windows between Mission Control Spaces using a minimal private CGS surface.
///
/// Intentionally avoids `CGSCopyWindowsWithOptionsAndTags` / `CGSAddWindowsToSpaces`,
/// which take out-parameters or layouts that are easy to mis-declare and have been
/// observed to SIGSEGV when called with incorrect nullability.
///
/// Returns `false` on any failure so the caller can fall back to display moves.
enum SpaceMover {
    typealias CGSConnectionID = UInt32
    typealias CGSSpaceID = UInt64

    /// Move `windowID` one Space left (direction < 0) or right (direction > 0).
    /// Returns `true` if a move was requested successfully.
    static func moveWindow(_ windowID: CGWindowID, direction: Int) -> Bool {
        guard direction != 0, windowID != 0 else { return false }
        guard let move = resolvedMoveSymbol() else { return false }

        let connection = CGSMainConnectionID()
        guard connection != 0 else { return false }

        guard let spacesInfo = copyManagedDisplaySpaces(connection), !spacesInfo.isEmpty else {
            return false
        }

        let preferred = preferredDisplayIndex(for: windowID, spacesInfoCount: spacesInfo.count)
        let order: [Int]
        if let preferred, spacesInfo.indices.contains(preferred) {
            order = [preferred] + spacesInfo.indices.filter { $0 != preferred }
        } else {
            order = Array(spacesInfo.indices)
        }

        for displayIndex in order {
            let display = spacesInfo[displayIndex]
            let spaces = spaceList(from: display)
            guard let currentID = currentSpaceID(from: display),
                  let spaceIndex = spaces.firstIndex(of: currentID)
            else { continue }

            let targetIndex = spaceIndex + (direction > 0 ? 1 : -1)
            guard spaces.indices.contains(targetIndex) else { continue }

            let targetSpace = spaces[targetIndex]
            let ids = [NSNumber(value: windowID)] as CFArray
            move(connection, ids, targetSpace)
            return true
        }
        return false
    }

    // MARK: - Managed Spaces parsing

    private static func copyManagedDisplaySpaces(_ connection: CGSConnectionID) -> [[String: Any]]? {
        guard let copy = resolvedCopySpacesSymbol() else { return nil }
        guard let raw = copy(connection)?.takeRetainedValue() else { return nil }
        return raw as? [[String: Any]]
    }

    private static func spaceList(from display: [String: Any]) -> [CGSSpaceID] {
        guard let spaces = display["Spaces"] as? [[String: Any]] else { return [] }
        return spaces.compactMap(spaceID(from:))
    }

    private static func currentSpaceID(from display: [String: Any]) -> CGSSpaceID? {
        guard let current = display["Current Space"] as? [String: Any] else { return nil }
        return spaceID(from: current)
    }

    private static func spaceID(from entry: [String: Any]) -> CGSSpaceID? {
        if let id = entry["id64"] as? CGSSpaceID { return id }
        if let id = entry["ManagedSpaceID"] as? CGSSpaceID { return id }
        if let number = entry["id64"] as? NSNumber { return number.uint64Value }
        if let number = entry["ManagedSpaceID"] as? NSNumber { return number.uint64Value }
        return nil
    }

    /// Match window to a left-to-right screen index via public CGWindowList bounds.
    private static func preferredDisplayIndex(
        for windowID: CGWindowID,
        spacesInfoCount: Int
    ) -> Int? {
        guard let bounds = windowBoundsAppKit(windowID: windowID) else { return nil }
        let ordered = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
        guard !ordered.isEmpty else { return nil }

        var bestIndex = 0
        var bestArea: CGFloat = -1
        for (index, screen) in ordered.enumerated() {
            let area = screen.frame.intersection(bounds).area
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        guard bestArea > 0 else { return nil }
        return bestIndex < spacesInfoCount ? bestIndex : nil
    }

    /// CGWindow bounds use a top-left origin on the main display; convert to AppKit.
    private static func windowBoundsAppKit(windowID: CGWindowID) -> CGRect? {
        guard
            let infoList = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]],
            let info = infoList.first,
            let bounds = info[kCGWindowBounds as String] as? CGRect
                ?? cgRect(from: info[kCGWindowBounds as String])
        else {
            return nil
        }

        let primaryMaxY = NSScreen.screens.first { $0.frame.origin == .zero }?.frame.maxY
            ?? NSScreen.main?.frame.maxY
            ?? 0
        return CGRect(
            x: bounds.origin.x,
            y: primaryMaxY - bounds.origin.y - bounds.height,
            width: bounds.width,
            height: bounds.height
        )
    }

    private static func cgRect(from value: Any?) -> CGRect? {
        guard let dict = value as? [String: Any] else { return nil }
        func num(_ key: String) -> CGFloat? {
            if let v = dict[key] as? CGFloat { return v }
            if let v = dict[key] as? Double { return CGFloat(v) }
            if let v = dict[key] as? NSNumber { return CGFloat(truncating: v) }
            return nil
        }
        guard let x = num("X"), let y = num("Y"), let w = num("Width"), let h = num("Height") else {
            return nil
        }
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // MARK: - Dynamic symbol resolution

    private typealias MainConnectionFn = @convention(c) () -> CGSConnectionID
    private typealias CopySpacesFn = @convention(c) (CGSConnectionID) -> Unmanaged<CFArray>?
    private typealias MoveWindowsFn = @convention(c) (CGSConnectionID, CFArray, CGSSpaceID) -> Void

    private static func resolvedCopySpacesSymbol() -> CopySpacesFn? {
        symbol("CGSCopyManagedDisplaySpaces")
    }

    private static func resolvedMoveSymbol() -> MoveWindowsFn? {
        symbol("CGSMoveWindowsToManagedSpace")
    }

    private static func CGSMainConnectionID() -> CGSConnectionID {
        let fn: MainConnectionFn? = symbol("CGSMainConnectionID")
        return fn?() ?? 0
    }

    private static func symbol<T>(_ name: String) -> T? {
        let paths = [
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
        ]
        for path in paths {
            if let handle = dlopen(path, RTLD_LAZY), let sym = dlsym(handle, name) {
                return unsafeBitCast(sym, to: T.self)
            }
        }
        if let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) {
            return unsafeBitCast(sym, to: T.self)
        }
        return nil
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
