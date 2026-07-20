import CoreGraphics
import Foundation

/// Lightweight assertions that run without XCTest (useful with Command Line Tools only).
public enum SelfTests {
    public static func runAll() -> Int {
        var failures = 0

        func check(_ name: String, _ condition: () -> Bool) {
            if condition() {
                print("  PASS  \(name)")
            } else {
                print("  FAIL  \(name)")
                failures += 1
            }
        }

        // Layout uses AX coordinates: origin top-left, Y increases downward.
        let screen = CGRect(x: 100, y: 50, width: 1200, height: 800)
        print("LayoutCalculator (AX coordinates)")

        check("left half") {
            LayoutCalculator.frame(for: .leftHalf, in: screen)
                == CGRect(x: 100, y: 50, width: 600, height: 800)
        }
        check("right half") {
            LayoutCalculator.frame(for: .rightHalf, in: screen)
                == CGRect(x: 700, y: 50, width: 600, height: 800)
        }
        check("center half") {
            LayoutCalculator.frame(for: .centerHalf, in: screen)
                == CGRect(x: 400, y: 50, width: 600, height: 800)
        }
        check("upper half is top (smaller Y)") {
            LayoutCalculator.frame(for: .upperHalf, in: screen)
                == CGRect(x: 100, y: 50, width: 1200, height: 400)
        }
        check("lower half is bottom (larger Y)") {
            LayoutCalculator.frame(for: .lowerHalf, in: screen)
                == CGRect(x: 100, y: 450, width: 1200, height: 400)
        }

        let left = LayoutCalculator.frame(for: .leftThird, in: screen)
        let center = LayoutCalculator.frame(for: .centerThird, in: screen)
        let right = LayoutCalculator.frame(for: .rightThird, in: screen)
        check("left third") { left == CGRect(x: 100, y: 50, width: 400, height: 800) }
        check("center third") { center == CGRect(x: 500, y: 50, width: 400, height: 800) }
        check("right third") { right == CGRect(x: 900, y: 50, width: 400, height: 800) }
        check("thirds sum to width") {
            left.width + center.width + right.width == screen.width
        }

        let twoL = LayoutCalculator.frame(for: .leftTwoThirds, in: screen)
        let twoC = LayoutCalculator.frame(for: .centerTwoThirds, in: screen)
        let twoR = LayoutCalculator.frame(for: .rightTwoThirds, in: screen)
        check("left two-thirds width") { twoL.width == 800 && twoL.origin.x == 100 }
        check("center two-thirds") { twoC.width == 800 && twoC.origin.x == 300 }
        check("right two-thirds") { twoR.width == 800 && twoR.origin.x == 500 }

        let q1 = LayoutCalculator.frame(for: .quarter1, in: screen)
        let q2 = LayoutCalculator.frame(for: .quarter2, in: screen)
        let q3 = LayoutCalculator.frame(for: .quarter3, in: screen)
        let q4 = LayoutCalculator.frame(for: .quarter4, in: screen)
        check("quarter 1") { q1 == CGRect(x: 100, y: 50, width: 300, height: 800) }
        check("quarter 2") { q2 == CGRect(x: 400, y: 50, width: 300, height: 800) }
        check("quarter 3") { q3 == CGRect(x: 700, y: 50, width: 300, height: 800) }
        check("quarter 4") { q4 == CGRect(x: 1000, y: 50, width: 300, height: 800) }
        check("quarters sum to width") {
            q1.width + q2.width + q3.width + q4.width == screen.width
        }

        check("fill") { LayoutCalculator.frame(for: .fill, in: screen) == screen }

        check("all placements contained") {
            WindowPlacement.allCases.allSatisfy { placement in
                screen.contains(LayoutCalculator.frame(for: placement, in: screen))
            }
        }

        let moved = LayoutCalculator.moveFrame(
            CGRect(x: 0, y: 0, width: 2000, height: 1000),
            toScreen: CGRect(x: 0, y: 0, width: 800, height: 600)
        )
        check("moveFrame clamps") {
            moved == CGRect(x: 0, y: 0, width: 800, height: 600)
        }

        let leftScreen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let rightScreen = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        check("screenIndex left-biased") {
            LayoutCalculator.screenIndex(
                containing: CGRect(x: 900, y: 100, width: 200, height: 200),
                screens: [leftScreen, rightScreen]
            ) == 0
        }
        check("screenIndex right-biased") {
            LayoutCalculator.screenIndex(
                containing: CGRect(x: 950, y: 100, width: 200, height: 200),
                screens: [leftScreen, rightScreen]
            ) == 1
        }

        check("adjacent wrap right") {
            LayoutCalculator.adjacentScreenIndex(current: 1, direction: 1, count: 2) == 0
        }
        check("adjacent wrap left") {
            LayoutCalculator.adjacentScreenIndex(current: 0, direction: -1, count: 2) == 1
        }
        check("adjacent nil for single screen") {
            LayoutCalculator.adjacentScreenIndex(current: 0, direction: 1, count: 1) == nil
        }

        print("HotKey mapping")
        check("leftHalf placement") { HotKeyAction.leftHalf.placement == .leftHalf }
        check("fill placement") { HotKeyAction.fill.placement == .fill }
        check("move actions have no placement") {
            HotKeyAction.moveSpaceLeft.placement == nil
                && HotKeyAction.moveSpaceRight.placement == nil
        }
        check("binding count matches actions") {
            HotKeyManager.bindings.count == HotKeyAction.allCases.count
        }

        let ctrlOpt = UInt32(controlKeyBits | optionKeyBits)
        let ctrlOptCmd = UInt32(controlKeyBits | optionKeyBits | cmdKeyBits)
        check("left half binding") {
            HotKeyManager.bindings.contains {
                $0.action == .leftHalf && $0.keyCode == 123 && $0.modifiers == ctrlOpt
            }
        }
        check("fill binding uses return") {
            HotKeyManager.bindings.contains {
                $0.action == .fill && $0.keyCode == 36 && $0.modifiers == ctrlOpt
            }
        }
        check("space move uses command") {
            HotKeyManager.bindings.contains {
                $0.action == .moveSpaceRight && $0.keyCode == 124 && $0.modifiers == ctrlOptCmd
            }
        }

        print("Coordinate conversion")
        let maxY: CGFloat = 900
        let cocoa = CGRect(x: 100, y: 50, width: 400, height: 300)
        let ax = ScreenGeometry.appKitToAX(cocoa, primaryMaxY: maxY)
        let back = ScreenGeometry.axToAppKit(ax, primaryMaxY: maxY)
        check("appKit↔AX inverse") { back == cocoa }
        check("AX Y from top") { ax.origin.y == maxY - cocoa.maxY }

        let upper = LayoutCalculator.frame(for: .upperHalf, in: screen)
        let lower = LayoutCalculator.frame(for: .lowerHalf, in: screen)
        check("upper has smaller Y than lower (AX)") { upper.minY < lower.minY }
        check("upper and lower equal height") { abs(upper.height - lower.height) < 0.001 }

        // Portrait: height > width → thirds / quarters / center-half go vertical.
        let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
        print("Portrait (vertical) layout")
        check("portrait orientation") { ScreenOrientation.of(portrait) == .portrait }
        check("landscape orientation") { ScreenOrientation.of(screen) == .landscape }

        check("portrait left/right halves unchanged") {
            LayoutCalculator.frame(for: .leftHalf, in: portrait)
                == CGRect(x: 0, y: 0, width: 400, height: 1200)
                && LayoutCalculator.frame(for: .rightHalf, in: portrait)
                == CGRect(x: 400, y: 0, width: 400, height: 1200)
        }
        check("portrait upper/lower halves unchanged") {
            LayoutCalculator.frame(for: .upperHalf, in: portrait)
                == CGRect(x: 0, y: 0, width: 800, height: 600)
                && LayoutCalculator.frame(for: .lowerHalf, in: portrait)
                == CGRect(x: 0, y: 600, width: 800, height: 600)
        }
        check("portrait center half is vertical") {
            LayoutCalculator.frame(for: .centerHalf, in: portrait)
                == CGRect(x: 0, y: 300, width: 800, height: 600)
        }

        let pTop = LayoutCalculator.frame(for: .leftThird, in: portrait)
        let pMid = LayoutCalculator.frame(for: .centerThird, in: portrait)
        let pBot = LayoutCalculator.frame(for: .rightThird, in: portrait)
        check("portrait D top third") { pTop == CGRect(x: 0, y: 0, width: 800, height: 400) }
        check("portrait F center third") { pMid == CGRect(x: 0, y: 400, width: 800, height: 400) }
        check("portrait G bottom third") { pBot == CGRect(x: 0, y: 800, width: 800, height: 400) }
        check("portrait thirds sum to height") {
            pTop.height + pMid.height + pBot.height == portrait.height
        }

        let pTwoTop = LayoutCalculator.frame(for: .leftTwoThirds, in: portrait)
        let pTwoMid = LayoutCalculator.frame(for: .centerTwoThirds, in: portrait)
        let pTwoBot = LayoutCalculator.frame(for: .rightTwoThirds, in: portrait)
        check("portrait E top two-thirds") {
            pTwoTop == CGRect(x: 0, y: 0, width: 800, height: 800)
        }
        check("portrait R center two-thirds") {
            pTwoMid == CGRect(x: 0, y: 200, width: 800, height: 800)
        }
        check("portrait T bottom two-thirds") {
            pTwoBot == CGRect(x: 0, y: 400, width: 800, height: 800)
        }

        let pq1 = LayoutCalculator.frame(for: .quarter1, in: portrait)
        let pq2 = LayoutCalculator.frame(for: .quarter2, in: portrait)
        let pq3 = LayoutCalculator.frame(for: .quarter3, in: portrait)
        let pq4 = LayoutCalculator.frame(for: .quarter4, in: portrait)
        check("portrait H top quarter") { pq1 == CGRect(x: 0, y: 0, width: 800, height: 300) }
        check("portrait J second quarter") { pq2 == CGRect(x: 0, y: 300, width: 800, height: 300) }
        check("portrait K third quarter") { pq3 == CGRect(x: 0, y: 600, width: 800, height: 300) }
        check("portrait L bottom quarter") { pq4 == CGRect(x: 0, y: 900, width: 800, height: 300) }
        check("portrait quarters sum to height") {
            pq1.height + pq2.height + pq3.height + pq4.height == portrait.height
        }
        check("all portrait placements contained") {
            WindowPlacement.allCases.allSatisfy { placement in
                portrait.contains(LayoutCalculator.frame(for: placement, in: portrait))
            }
        }

        print("Frame transaction helpers")
        let fromQuarter = CGSize(width: 300, height: 800)
        let toHalf = CGSize(width: 600, height: 800)
        let mid = LayoutCalculator.intermediateSize(current: fromQuarter, target: toHalf)
        check("intermediate keeps smaller width") {
            mid.width == 300 && mid.height == 800
        }
        let fromLarge = CGSize(width: 1200, height: 800)
        let toSmall = CGSize(width: 300, height: 400)
        let mid2 = LayoutCalculator.intermediateSize(current: fromLarge, target: toSmall)
        check("intermediate shrinks both axes") {
            mid2.width == 300 && mid2.height == 400
        }

        if failures == 0 {
            print("\nAll self-tests passed.")
        } else {
            print("\n\(failures) self-test(s) failed.")
        }
        return failures
    }
}

// Match controlKey / optionKey / cmdKey from Carbon Events.h.
private let controlKeyBits: Int = 1 << 12
private let optionKeyBits: Int = 1 << 11
private let cmdKeyBits: Int = 1 << 8
