import CoreGraphics
import XCTest
@testable import OpenWindowManagerLib

/// Layout math uses AX coordinates (origin top-left, Y increases downward).
final class LayoutTests: XCTestCase {
    private let screen = CGRect(x: 100, y: 50, width: 1200, height: 800)

    func testLeftHalf() {
        let frame = LayoutCalculator.frame(for: .leftHalf, in: screen)
        XCTAssertEqual(frame, CGRect(x: 100, y: 50, width: 600, height: 800))
    }

    func testRightHalf() {
        let frame = LayoutCalculator.frame(for: .rightHalf, in: screen)
        XCTAssertEqual(frame, CGRect(x: 700, y: 50, width: 600, height: 800))
    }

    func testCenterHalf() {
        let frame = LayoutCalculator.frame(for: .centerHalf, in: screen)
        XCTAssertEqual(frame, CGRect(x: 400, y: 50, width: 600, height: 800))
    }

    func testUpperHalfIsTopOfScreenInAX() {
        // Smaller Y = higher on screen in AX coordinates.
        let frame = LayoutCalculator.frame(for: .upperHalf, in: screen)
        XCTAssertEqual(frame, CGRect(x: 100, y: 50, width: 1200, height: 400))
    }

    func testLowerHalf() {
        let frame = LayoutCalculator.frame(for: .lowerHalf, in: screen)
        XCTAssertEqual(frame, CGRect(x: 100, y: 450, width: 1200, height: 400))
    }

    func testThirdsPartitionWidth() {
        let left = LayoutCalculator.frame(for: .leftThird, in: screen)
        let center = LayoutCalculator.frame(for: .centerThird, in: screen)
        let right = LayoutCalculator.frame(for: .rightThird, in: screen)

        XCTAssertEqual(left, CGRect(x: 100, y: 50, width: 400, height: 800))
        XCTAssertEqual(center, CGRect(x: 500, y: 50, width: 400, height: 800))
        XCTAssertEqual(right, CGRect(x: 900, y: 50, width: 400, height: 800))
        XCTAssertEqual(left.width + center.width + right.width, screen.width)
    }

    func testTwoThirdsPlacements() {
        let left = LayoutCalculator.frame(for: .leftTwoThirds, in: screen)
        let center = LayoutCalculator.frame(for: .centerTwoThirds, in: screen)
        let right = LayoutCalculator.frame(for: .rightTwoThirds, in: screen)

        XCTAssertEqual(left.width, 800)
        XCTAssertEqual(center.width, 800)
        XCTAssertEqual(right.width, 800)
        XCTAssertEqual(left.origin.x, 100)
        XCTAssertEqual(center.origin.x, 100 + 200)
        XCTAssertEqual(right.origin.x, 100 + 400)
    }

    func testQuartersLeftToRight() {
        let q1 = LayoutCalculator.frame(for: .quarter1, in: screen)
        let q2 = LayoutCalculator.frame(for: .quarter2, in: screen)
        let q3 = LayoutCalculator.frame(for: .quarter3, in: screen)
        let q4 = LayoutCalculator.frame(for: .quarter4, in: screen)

        XCTAssertEqual(q1, CGRect(x: 100, y: 50, width: 300, height: 800))
        XCTAssertEqual(q2, CGRect(x: 400, y: 50, width: 300, height: 800))
        XCTAssertEqual(q3, CGRect(x: 700, y: 50, width: 300, height: 800))
        XCTAssertEqual(q4, CGRect(x: 1000, y: 50, width: 300, height: 800))
        XCTAssertEqual(q1.width + q2.width + q3.width + q4.width, screen.width)
    }

    func testFillMatchesScreen() {
        XCTAssertEqual(LayoutCalculator.frame(for: .fill, in: screen), screen)
    }

    func testAllPlacementsContainedInScreen() {
        for placement in WindowPlacement.allCases {
            let frame = LayoutCalculator.frame(for: placement, in: screen)
            XCTAssertTrue(
                screen.contains(frame),
                "\(placement) escapes screen: \(frame)"
            )
        }
    }

    func testMoveFrameCentersAndClamps() {
        let large = CGRect(x: 0, y: 0, width: 2000, height: 1000)
        let target = CGRect(x: 0, y: 0, width: 800, height: 600)
        let moved = LayoutCalculator.moveFrame(large, toScreen: target)
        XCTAssertEqual(moved.width, 800)
        XCTAssertEqual(moved.height, 600)
        XCTAssertEqual(moved.origin, target.origin)
    }

    func testScreenIndexPicksLargestIntersection() {
        let left = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let right = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let window = CGRect(x: 900, y: 100, width: 200, height: 200)
        XCTAssertEqual(
            LayoutCalculator.screenIndex(containing: window, screens: [left, right]),
            0
        )

        let mostlyRight = CGRect(x: 950, y: 100, width: 200, height: 200)
        XCTAssertEqual(
            LayoutCalculator.screenIndex(containing: mostlyRight, screens: [left, right]),
            1
        )
    }

    func testAdjacentScreenIndexWraps() {
        XCTAssertEqual(LayoutCalculator.adjacentScreenIndex(current: 0, direction: 1, count: 2), 1)
        XCTAssertEqual(LayoutCalculator.adjacentScreenIndex(current: 1, direction: 1, count: 2), 0)
        XCTAssertEqual(LayoutCalculator.adjacentScreenIndex(current: 0, direction: -1, count: 2), 1)
        XCTAssertNil(LayoutCalculator.adjacentScreenIndex(current: 0, direction: 1, count: 1))
        XCTAssertNil(LayoutCalculator.adjacentScreenIndex(current: 0, direction: 1, count: 0))
    }

    func testHotKeyPlacementMapping() {
        XCTAssertEqual(HotKeyAction.leftHalf.placement, .leftHalf)
        XCTAssertEqual(HotKeyAction.fill.placement, .fill)
        XCTAssertEqual(HotKeyAction.quarter4.placement, .quarter4)
        XCTAssertNil(HotKeyAction.stretch.placement)
        XCTAssertNil(HotKeyAction.nudgeLeft.placement)
        XCTAssertNil(HotKeyAction.nudgeFineLeft.placement)
        XCTAssertNil(HotKeyAction.nudgeCoarseRight.placement)
        XCTAssertEqual(HotKeyAction.nudgeFineLeft.nudge?.amount, 1)
        XCTAssertEqual(HotKeyAction.nudgeCoarseRight.nudge?.amount, 50)
        XCTAssertTrue(HotKeyAction.nudgeLeft.repeatsWhileHeld)
        XCTAssertNil(HotKeyAction.moveSpaceLeft.placement)
        XCTAssertNil(HotKeyAction.moveSpaceRight.placement)
        XCTAssertEqual(HotKeyManager.defaultBindings.count, HotKeyAction.allCases.count)
    }

    func testStretchKeepsOrthogonalAxis() {
        let window = CGRect(x: 200, y: 300, width: 400, height: 250)
        XCTAssertEqual(
            LayoutCalculator.stretchFrame(window, in: screen),
            CGRect(x: 200, y: 50, width: 400, height: 800)
        )

        let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
        XCTAssertEqual(
            LayoutCalculator.stretchFrame(window, in: portrait),
            CGRect(x: 0, y: 300, width: 800, height: 250)
        )
    }

    func testNudgeFollowsOrientation() {
        let window = CGRect(x: 200, y: 300, width: 400, height: 250)
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: -1, in: screen),
            CGRect(x: 180, y: 300, width: 400, height: 250)
        )
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: 1, in: screen),
            CGRect(x: 220, y: 300, width: 400, height: 250)
        )

        let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: -1, in: portrait),
            CGRect(x: 200, y: 280, width: 400, height: 250)
        )
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: 1, in: portrait),
            CGRect(x: 200, y: 320, width: 400, height: 250)
        )
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: -1, amount: 1, in: screen),
            CGRect(x: 199, y: 300, width: 400, height: 250)
        )
        XCTAssertEqual(
            LayoutCalculator.nudgeFrame(window, direction: 1, amount: 50, in: screen),
            CGRect(x: 250, y: 300, width: 400, height: 250)
        )
    }

    func testAppKitAXConversionIsInverse() {
        let primaryMaxY: CGFloat = 900
        let cocoa = CGRect(x: 100, y: 50, width: 400, height: 300)
        let ax = ScreenGeometry.appKitToAX(cocoa, primaryMaxY: primaryMaxY)
        let back = ScreenGeometry.axToAppKit(ax, primaryMaxY: primaryMaxY)
        XCTAssertEqual(back, cocoa)
        XCTAssertEqual(ax.origin.y, primaryMaxY - cocoa.maxY)
    }

    func testPortraitOrientationUsesVerticalTiles() {
        let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
        XCTAssertEqual(ScreenOrientation.of(portrait), .portrait)
        XCTAssertEqual(ScreenOrientation.of(screen), .landscape)

        // Edge halves unchanged.
        XCTAssertEqual(
            LayoutCalculator.frame(for: .leftHalf, in: portrait),
            CGRect(x: 0, y: 0, width: 400, height: 1200)
        )
        XCTAssertEqual(
            LayoutCalculator.frame(for: .upperHalf, in: portrait),
            CGRect(x: 0, y: 0, width: 800, height: 600)
        )

        // Center half stacks vertically.
        XCTAssertEqual(
            LayoutCalculator.frame(for: .centerHalf, in: portrait),
            CGRect(x: 0, y: 300, width: 800, height: 600)
        )

        // Thirds top → bottom.
        XCTAssertEqual(
            LayoutCalculator.frame(for: .leftThird, in: portrait),
            CGRect(x: 0, y: 0, width: 800, height: 400)
        )
        XCTAssertEqual(
            LayoutCalculator.frame(for: .centerThird, in: portrait),
            CGRect(x: 0, y: 400, width: 800, height: 400)
        )
        XCTAssertEqual(
            LayoutCalculator.frame(for: .rightThird, in: portrait),
            CGRect(x: 0, y: 800, width: 800, height: 400)
        )

        // Quarters top → bottom.
        XCTAssertEqual(
            LayoutCalculator.frame(for: .quarter1, in: portrait),
            CGRect(x: 0, y: 0, width: 800, height: 300)
        )
        XCTAssertEqual(
            LayoutCalculator.frame(for: .quarter4, in: portrait),
            CGRect(x: 0, y: 900, width: 800, height: 300)
        )

        for placement in WindowPlacement.allCases {
            let frame = LayoutCalculator.frame(for: placement, in: portrait)
            XCTAssertTrue(portrait.contains(frame), "\(placement) escapes: \(frame)")
        }
    }
}
