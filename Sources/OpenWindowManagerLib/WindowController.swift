import AppKit
import ApplicationServices
import CoreGraphics

/// Errors raised while talking to the Accessibility API.
public enum WindowControllerError: Error, Equatable, CustomStringConvertible {
    case accessibilityNotTrusted
    case noFrontmostApplication
    case noFocusedWindow
    case attributeReadFailed(String)
    case attributeWriteFailed(String)

    public var description: String {
        switch self {
        case .accessibilityNotTrusted:
            return "Accessibility permission is not granted. Enable OpenWindowManager.app in System Settings → Privacy & Security → Accessibility, then restart (launchctl kickstart -k \"gui/$(id -u)/com.openwindowmanager\")."
        case .noFrontmostApplication:
            return "No frontmost application."
        case .noFocusedWindow:
            return "No focused window."
        case .attributeReadFailed(let name):
            return "Failed to read accessibility attribute: \(name)"
        case .attributeWriteFailed(let name):
            return "Failed to write accessibility attribute: \(name)"
        }
    }
}

/// Reads and writes the focused window's frame via Accessibility.
///
/// Window get/set stays in **AX global coordinates** (top-left origin, Y down).
/// `NSScreen` frames are converted into that space once per operation so layout math
/// never crosses coordinate systems mid-flight.
public final class WindowController: @unchecked Sendable {
    public init() {}

    public static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func apply(_ placement: WindowPlacement) throws {
        try ensureTrusted()
        let window = try focusedWindow()
        try normalizeWindowState(window)

        let current = try axFrame(of: window)
        let screenFrame = axVisibleFrame(containing: current)
        let target = LayoutCalculator.frame(for: placement, in: screenFrame)
        try setAXFrame(target, of: window)
    }

    /// Fill the screen along its short axis; keep the other axis and that origin.
    public func stretch() throws {
        try ensureTrusted()
        let window = try focusedWindow()
        try normalizeWindowState(window)

        let current = try axFrame(of: window)
        let screenFrame = axVisibleFrame(containing: current)
        let target = LayoutCalculator.stretchFrame(current, in: screenFrame)
        try setAXFrame(target, of: window)
    }

    /// Move the focused window by `amount` pixels without resizing.
    /// Negative `direction` is left (up on portrait); positive is right (down on portrait).
    public func nudge(
        direction: Int,
        amount: CGFloat = LayoutCalculator.nudgeDistance
    ) throws {
        try ensureTrusted()
        let window = try focusedWindow()
        try normalizeWindowState(window)

        let current = try axFrame(of: window)
        let screenFrame = axVisibleFrame(containing: current)
        let target = LayoutCalculator.nudgeFrame(
            current,
            direction: direction,
            amount: amount,
            in: screenFrame
        )
        // Position only — the full shrink/grow transaction is too slow for hold-to-repeat.
        try writePosition(
            CGPoint(x: target.origin.x.rounded(), y: target.origin.y.rounded()),
            of: window
        )
    }

    /// Move the focused window to the adjacent display (left/right), preserving size.
    public func moveToAdjacentDisplay(direction: Int) throws {
        try ensureTrusted()
        let window = try focusedWindow()
        try normalizeWindowState(window)

        let current = try axFrame(of: window)
        let screens = orderedAXVisibleFrames()
        guard let index = LayoutCalculator.screenIndex(containing: current, screens: screens),
              let next = LayoutCalculator.adjacentScreenIndex(
                current: index,
                direction: direction,
                count: screens.count
              )
        else {
            return
        }
        let target = LayoutCalculator.moveFrame(current, toScreen: screens[next])
        try setAXFrame(target, of: window)
    }

    /// Move across Spaces when possible; on multi-monitor setups prefer display moves
    /// (pure AX — no private CGS) so “another display” cannot SIGSEGV.
    public func moveToAdjacentSpace(direction: Int) throws {
        try ensureTrusted()
        let window = try focusedWindow()
        try normalizeWindowState(window)
        let currentFrame = try axFrame(of: window)

        // Multi-monitor: pure Accessibility display move (stable).
        if NSScreen.screens.count > 1 {
            try moveToAdjacentDisplay(direction: direction)
            return
        }

        // Single display: best-effort Space move via minimal CGS surface.
        if let windowID = cgWindowID(of: window),
           SpaceMover.moveWindow(windowID, direction: direction) {
            try setAXFrame(currentFrame, of: window)
        }
    }

    // MARK: - Internals

    /// Check Accessibility. Never pass `prompt: true` from a hotkey — that re-opens
    /// the system dialog on every keypress when TCC is stale.
    private func ensureTrusted() throws {
        guard Self.isAccessibilityTrusted(prompt: false) else {
            throw WindowControllerError.accessibilityNotTrusted
        }
    }

    private func focusedWindow() throws -> AXUIElement {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            throw WindowControllerError.noFrontmostApplication
        }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        // Electron / Chromium apps often need this cleared or AX size writes are ignored.
        AXUIElementSetAttributeValue(
            appElement,
            "AXEnhancedUserInterface" as CFString,
            kCFBooleanFalse
        )

        var windowObject: AnyObject?
        let result = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedWindowAttribute as CFString,
            &windowObject
        )
        if result == .success, let window = windowObject {
            return window as! AXUIElement
        }

        var mainObject: AnyObject?
        let mainResult = AXUIElementCopyAttributeValue(
            appElement,
            kAXMainWindowAttribute as CFString,
            &mainObject
        )
        guard mainResult == .success, let mainWindow = mainObject else {
            throw WindowControllerError.noFocusedWindow
        }
        return mainWindow as! AXUIElement
    }

    private func normalizeWindowState(_ window: AXUIElement) throws {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
    }

    /// Raw AX frame (top-left origin, Y down). No conversion.
    private func axFrame(of window: AXUIElement) throws -> CGRect {
        var positionObject: AnyObject?
        var sizeObject: AnyObject?

        let posStatus = AXUIElementCopyAttributeValue(
            window,
            kAXPositionAttribute as CFString,
            &positionObject
        )
        let sizeStatus = AXUIElementCopyAttributeValue(
            window,
            kAXSizeAttribute as CFString,
            &sizeObject
        )
        guard posStatus == .success, let positionValue = positionObject,
              sizeStatus == .success, let sizeValue = sizeObject
        else {
            throw WindowControllerError.attributeReadFailed("position/size")
        }

        var position = CGPoint.zero
        var size = CGSize.zero
        if !AXValueGetValue(positionValue as! AXValue, .cgPoint, &position) {
            throw WindowControllerError.attributeReadFailed("position")
        }
        if !AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) {
            throw WindowControllerError.attributeReadFailed("size")
        }
        return CGRect(origin: position, size: size)
    }

    /// Write frame in AX coordinates so one hotkey press reaches both size and position.
    ///
    /// AppKit apps typically constrain each AX mutation against the *current* frame
    /// (e.g. refuse to grow off-screen, or only honor one of size/position per turn).
    /// Strategy:
    /// 1. Shrink to a size that fits at either location
    /// 2. Move to the target origin
    /// 3. Grow to the target size and re-pin origin
    /// 4. If still wrong, yield briefly and retry (lets the target app commit)
    private func setAXFrame(_ frame: CGRect, of window: AXUIElement) throws {
        let desired = CGRect(
            x: frame.origin.x.rounded(),
            y: frame.origin.y.rounded(),
            width: max(1, frame.size.width.rounded()),
            height: max(1, frame.size.height.rounded())
        )

        try applyFrameTransaction(desired, of: window)

        // Many apps only fully commit after the run loop turns; re-assert until close.
        let delays: [CFTimeInterval] = [0.012, 0.02, 0.03, 0.05]
        for delay in delays {
            let actual = try axFrame(of: window)
            if framesApproximatelyEqual(actual, desired) {
                return
            }
            CFRunLoopRunInMode(.defaultMode, delay, false)
            try applyFrameTransaction(desired, of: window)
        }
    }

    /// One shrink → move → grow transaction.
    private func applyFrameTransaction(_ desired: CGRect, of window: AXUIElement) throws {
        let current = try axFrame(of: window)

        // Phase 1: shrink first so the window can move without off-screen growth clamps.
        let shrunk = LayoutCalculator.intermediateSize(current: current.size, target: desired.size)
        if !sizesApproximatelyEqual(current.size, shrunk) {
            try writeSize(shrunk, of: window)
            yieldForAX()
        }

        // Phase 2: park top-left at the destination (still at the small size).
        let afterShrink = try axFrame(of: window)
        if !pointsApproximatelyEqual(afterShrink.origin, desired.origin) {
            try writePosition(desired.origin, of: window)
            yieldForAX()
        }

        // Phase 3: expand to the final size, then re-pin origin (growth can shift anchors).
        try writeSize(desired.size, of: window)
        yieldForAX()
        try writePosition(desired.origin, of: window)
        yieldForAX()
        try writeSize(desired.size, of: window)
        try writePosition(desired.origin, of: window)
    }

    /// Let the target app commit Accessibility mutations (nested run-loop turn).
    private func yieldForAX(_ seconds: CFTimeInterval = 0.008) {
        CFRunLoopRunInMode(.defaultMode, seconds, false)
    }

    private func writePosition(_ position: CGPoint, of window: AXUIElement) throws {
        var value = position
        guard let axValue = AXValueCreate(.cgPoint, &value) else {
            throw WindowControllerError.attributeWriteFailed("position")
        }
        let status = AXUIElementSetAttributeValue(
            window,
            kAXPositionAttribute as CFString,
            axValue
        )
        guard status == .success else {
            throw WindowControllerError.attributeWriteFailed("position")
        }
    }

    private func writeSize(_ size: CGSize, of window: AXUIElement) throws {
        var value = size
        guard let axValue = AXValueCreate(.cgSize, &value) else {
            throw WindowControllerError.attributeWriteFailed("size")
        }
        let status = AXUIElementSetAttributeValue(
            window,
            kAXSizeAttribute as CFString,
            axValue
        )
        guard status == .success else {
            throw WindowControllerError.attributeWriteFailed("size")
        }
    }

    private func framesApproximatelyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 3) -> Bool {
        pointsApproximatelyEqual(a.origin, b.origin, tolerance: tolerance)
            && sizesApproximatelyEqual(a.size, b.size, tolerance: tolerance)
    }

    private func pointsApproximatelyEqual(_ a: CGPoint, _ b: CGPoint, tolerance: CGFloat = 3) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }

    private func sizesApproximatelyEqual(_ a: CGSize, _ b: CGSize, tolerance: CGFloat = 3) -> Bool {
        abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    private func primaryMaxY() -> CGFloat {
        if let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
            return primary.frame.maxY
        }
        return NSScreen.main?.frame.maxY ?? NSScreen.screens.first?.frame.maxY ?? 0
    }

    private func axVisibleFrame(of screen: NSScreen) -> CGRect {
        ScreenGeometry.appKitToAX(screen.visibleFrame, primaryMaxY: primaryMaxY())
    }

    private func axFrameOfScreen(_ screen: NSScreen) -> CGRect {
        ScreenGeometry.appKitToAX(screen.frame, primaryMaxY: primaryMaxY())
    }

    private func orderedScreens() -> [NSScreen] {
        NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
    }

    private func orderedAXVisibleFrames() -> [CGRect] {
        orderedScreens().map { axVisibleFrame(of: $0) }
    }

    private func axVisibleFrame(containing windowFrame: CGRect) -> CGRect {
        let screens = orderedScreens()
        var best: NSScreen?
        var bestArea: CGFloat = -1
        for screen in screens {
            let area = axFrameOfScreen(screen).intersection(windowFrame).area
            if area > bestArea {
                bestArea = area
                best = screen
            }
        }
        if let best, bestArea > 0 {
            return axVisibleFrame(of: best)
        }

        let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        let nearest = screens.min { a, b in
            let fa = axFrameOfScreen(a)
            let fb = axFrameOfScreen(b)
            let da = hypot(fa.midX - center.x, fa.midY - center.y)
            let db = hypot(fb.midX - center.x, fb.midY - center.y)
            return da < db
        }
        if let nearest {
            return axVisibleFrame(of: nearest)
        }
        return .zero
    }

    private func cgWindowID(of window: AXUIElement) -> CGWindowID? {
        var windowNumber: CGWindowID = 0
        let result = _AXUIElementGetWindow(window, &windowNumber)
        guard result == .success, windowNumber != 0 else { return nil }
        return windowNumber
    }
}

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(
    _ element: AXUIElement,
    _ identifier: UnsafeMutablePointer<CGWindowID>
) -> AXError

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
