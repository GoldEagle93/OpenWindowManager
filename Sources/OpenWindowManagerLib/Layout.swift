import CoreGraphics

/// Named window placements relative to a screen's usable (visible) frame.
public enum WindowPlacement: String, CaseIterable, Sendable {
    case leftHalf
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
}

/// Landscape vs portrait tiling for orientation-sensitive placements.
public enum ScreenOrientation: Sendable {
    /// Width ≥ height — thirds / quarters / center-half run along the horizontal axis.
    case landscape
    /// Height > width — those placements run along the vertical axis instead.
    case portrait

    public static func of(_ frame: CGRect) -> ScreenOrientation {
        frame.height > frame.width ? .portrait : .landscape
    }
}

/// Pure geometry helpers for tiling a window into a screen frame.
///
/// Coordinate system is **Accessibility / Quartz global screen space**:
/// origin at the **top-left** of the primary display, **Y increases downward**.
/// Pass screen frames that already use this system (see `ScreenGeometry`).
///
/// Edge halves (left / right / upper / lower) are orientation-independent.
/// Center half, thirds, two-thirds, and quarters follow the long axis of the screen:
/// horizontal on landscape monitors, vertical on portrait monitors.
public enum LayoutCalculator {
    /// Compute the destination frame for `placement` inside `screenFrame`.
    /// Orientation is inferred from the frame (portrait when height > width).
    public static func frame(
        for placement: WindowPlacement,
        in screenFrame: CGRect
    ) -> CGRect {
        frame(for: placement, in: screenFrame, orientation: .of(screenFrame))
    }

    /// Same as `frame(for:in:)` with an explicit orientation (useful in tests).
    public static func frame(
        for placement: WindowPlacement,
        in screenFrame: CGRect,
        orientation: ScreenOrientation
    ) -> CGRect {
        let x = screenFrame.origin.x
        let y = screenFrame.origin.y
        let w = screenFrame.width
        let h = screenFrame.height

        switch placement {
        // Edge halves — identical on landscape and portrait.
        case .leftHalf:
            return CGRect(x: x, y: y, width: w / 2, height: h)
        case .rightHalf:
            return CGRect(x: x + w / 2, y: y, width: w / 2, height: h)
        case .upperHalf:
            // AX: smaller Y is higher on the physical screen
            return CGRect(x: x, y: y, width: w, height: h / 2)
        case .lowerHalf:
            return CGRect(x: x, y: y + h / 2, width: w, height: h / 2)

        case .centerHalf:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 4, y: y, width: w / 2, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 4, width: w, height: h / 2)
            }

        case .leftThird:
            switch orientation {
            case .landscape:
                return CGRect(x: x, y: y, width: w / 3, height: h)
            case .portrait:
                // Top third
                return CGRect(x: x, y: y, width: w, height: h / 3)
            }
        case .centerThird:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 3, y: y, width: w / 3, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 3, width: w, height: h / 3)
            }
        case .rightThird:
            switch orientation {
            case .landscape:
                return CGRect(x: x + 2 * w / 3, y: y, width: w / 3, height: h)
            case .portrait:
                // Bottom third
                return CGRect(x: x, y: y + 2 * h / 3, width: w, height: h / 3)
            }

        case .leftTwoThirds:
            switch orientation {
            case .landscape:
                return CGRect(x: x, y: y, width: 2 * w / 3, height: h)
            case .portrait:
                return CGRect(x: x, y: y, width: w, height: 2 * h / 3)
            }
        case .centerTwoThirds:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 6, y: y, width: 2 * w / 3, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 6, width: w, height: 2 * h / 3)
            }
        case .rightTwoThirds:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 3, y: y, width: 2 * w / 3, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 3, width: w, height: 2 * h / 3)
            }

        case .quarter1:
            switch orientation {
            case .landscape:
                return CGRect(x: x, y: y, width: w / 4, height: h)
            case .portrait:
                return CGRect(x: x, y: y, width: w, height: h / 4)
            }
        case .quarter2:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 4, y: y, width: w / 4, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 4, width: w, height: h / 4)
            }
        case .quarter3:
            switch orientation {
            case .landscape:
                return CGRect(x: x + w / 2, y: y, width: w / 4, height: h)
            case .portrait:
                return CGRect(x: x, y: y + h / 2, width: w, height: h / 4)
            }
        case .quarter4:
            switch orientation {
            case .landscape:
                return CGRect(x: x + 3 * w / 4, y: y, width: w / 4, height: h)
            case .portrait:
                return CGRect(x: x, y: y + 3 * h / 4, width: w, height: h / 4)
            }

        case .fill:
            return screenFrame
        }
    }

    /// Distances used by the nudge hotkeys, in Accessibility pixels.
    public static let nudgeDistance: CGFloat = 20
    public static let nudgeFineDistance: CGFloat = 1
    public static let nudgeCoarseDistance: CGFloat = 50

    /// Stretch along the screen's short axis, keeping the other axis unchanged.
    ///
    /// Landscape: fill the screen's height; keep the window's x and width.
    /// Portrait: fill the screen's width; keep the window's y and height.
    public static func stretchFrame(
        _ frame: CGRect,
        in screenFrame: CGRect
    ) -> CGRect {
        stretchFrame(frame, in: screenFrame, orientation: .of(screenFrame))
    }

    /// Same as `stretchFrame(_:in:)` with an explicit orientation (useful in tests).
    public static func stretchFrame(
        _ frame: CGRect,
        in screenFrame: CGRect,
        orientation: ScreenOrientation
    ) -> CGRect {
        switch orientation {
        case .landscape:
            return CGRect(
                x: frame.origin.x,
                y: screenFrame.origin.y,
                width: frame.width,
                height: screenFrame.height
            )
        case .portrait:
            return CGRect(
                x: screenFrame.origin.x,
                y: frame.origin.y,
                width: screenFrame.width,
                height: frame.height
            )
        }
    }

    /// Slide a window by `amount` pixels without changing its size.
    ///
    /// Landscape: negative `direction` is left, positive is right.
    /// Portrait: negative `direction` is up, positive is down (AX Y increases downward).
    public static func nudgeFrame(
        _ frame: CGRect,
        direction: Int,
        amount: CGFloat = nudgeDistance,
        in screenFrame: CGRect
    ) -> CGRect {
        nudgeFrame(
            frame,
            direction: direction,
            amount: amount,
            orientation: .of(screenFrame)
        )
    }

    /// Same as `nudgeFrame(_:direction:amount:in:)` with an explicit orientation.
    public static func nudgeFrame(
        _ frame: CGRect,
        direction: Int,
        amount: CGFloat = nudgeDistance,
        orientation: ScreenOrientation
    ) -> CGRect {
        let delta = CGFloat(direction) * amount
        switch orientation {
        case .landscape:
            return frame.offsetBy(dx: delta, dy: 0)
        case .portrait:
            return frame.offsetBy(dx: 0, dy: delta)
        }
    }

    /// Translate a window frame so its center lands on another screen while
    /// preserving size, clamped so the window stays fully on that screen when possible.
    public static func moveFrame(
        _ frame: CGRect,
        toScreen screenFrame: CGRect
    ) -> CGRect {
        var size = frame.size
        size.width = min(size.width, screenFrame.width)
        size.height = min(size.height, screenFrame.height)

        let origin = CGPoint(
            x: screenFrame.midX - size.width / 2,
            y: screenFrame.midY - size.height / 2
        )
        return CGRect(origin: origin, size: size)
    }

    /// Pick the screen whose frame contains the largest intersection with `windowFrame`.
    public static func screenIndex(
        containing windowFrame: CGRect,
        screens: [CGRect]
    ) -> Int? {
        guard !screens.isEmpty else { return nil }

        var bestIndex = 0
        var bestArea: CGFloat = -1
        for (index, screen) in screens.enumerated() {
            let area = windowFrame.intersection(screen).area
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        if bestArea > 0 {
            return bestIndex
        }

        let windowCenter = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        var nearest = 0
        var nearestDistance = CGFloat.greatestFiniteMagnitude
        for (index, screen) in screens.enumerated() {
            let screenCenter = CGPoint(x: screen.midX, y: screen.midY)
            let dx = windowCenter.x - screenCenter.x
            let dy = windowCenter.y - screenCenter.y
            let distance = dx * dx + dy * dy
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = index
            }
        }
        return nearest
    }

    /// Adjacent screen index stepping left (−1) or right (+1), wrapping around.
    public static func adjacentScreenIndex(
        current: Int,
        direction: Int,
        count: Int
    ) -> Int? {
        guard count > 1 else { return nil }
        let next = (current + direction) % count
        return next >= 0 ? next : next + count
    }

    /// Intermediate size used before moving: never larger than current or target,
    /// so the window can travel without off-screen growth clamps.
    public static func intermediateSize(current: CGSize, target: CGSize) -> CGSize {
        CGSize(
            width: min(current.width, target.width),
            height: min(current.height, target.height)
        )
    }
}

/// Converts AppKit `NSScreen` frames into Accessibility global coordinates.
public enum ScreenGeometry {
    /// Primary display maxY from a list of AppKit screen frames (origin-zero screen preferred).
    public static func primaryMaxY(fromAppKitScreens screens: [CGRect]) -> CGFloat {
        if let primary = screens.first(where: { $0.origin == .zero }) {
            return primary.maxY
        }
        return screens.map(\.maxY).max() ?? 0
    }

    /// AppKit bottom-left rect → AX top-left (Y down from primary top).
    public static func appKitToAX(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryMaxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// AX top-left rect → AppKit bottom-left.
    public static func axToAppKit(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryMaxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
