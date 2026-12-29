import XCTest
@testable import Toolbelt

final class WindowAndAlertTests: XCTestCase {
    func testSwitcherGridKeepsFullThumbnailsWhenTheyFit() {
        let grid = SwitcherGrid.fitting(count: 6, in: CGSize(width: 1_728, height: 1_080), iconSize: 64, showsThumbnails: true)

        XCTAssertEqual(grid.columns, 6)
        XCTAssertEqual(grid.thumbnailHeight, SwitcherGrid.thumbnailHeight)
    }

    func testSwitcherGridAlwaysFitsTheScreen() {
        let screen = CGSize(width: 1_280, height: 775)
        for showsThumbnails in [true, false] {
            for count in 1...70 {
                let grid = SwitcherGrid.fitting(count: count, in: screen, iconSize: 88, showsThumbnails: showsThumbnails)
                XCTAssertTrue(grid.columns * grid.rows >= count, "\(count) windows")
                XCTAssertTrue(grid.contentSize.width + SwitcherGrid.padding * 2 <= screen.width, "\(count) windows")
                XCTAssertTrue(grid.contentSize.height + SwitcherGrid.padding * 2 <= screen.height, "\(count) windows")
            }
        }
    }

    func testRepeatedWindowIdentifiersAreListedOnce() {
        let windows = [7, 7, 9].map { identifier in
            SwitchableWindow(windowID: identifier, processIdentifier: 1, element: nil, title: "", applicationName: "App", icon: nil, state: .visible)
        }

        XCTAssertEqual(WindowCatalog.uniqueWindows(windows).map(\.windowID), [7, 9])
    }

    func testWindowMemoryReturnsToTheFrameBeforeTheFirstLayout() {
        let original = CGRect(x: 100, y: 100, width: 800, height: 600)
        let left = CGRect(x: 0, y: 0, width: 700, height: 900)
        let right = CGRect(x: 700, y: 0, width: 700, height: 900)
        var memory = WindowFrameMemory()
        memory.record(window: 1, before: original, after: left)
        memory.record(window: 1, before: left, after: right)

        XCTAssertEqual(memory.original(of: 1), original)
    }

    func testWindowMemoryStartsOverWhenTheUserMovesTheWindow() {
        let left = CGRect(x: 0, y: 0, width: 700, height: 900)
        let dragged = CGRect(x: 300, y: 200, width: 640, height: 480)
        var memory = WindowFrameMemory()
        memory.record(window: 1, before: CGRect(x: 100, y: 100, width: 800, height: 600), after: left)
        memory.record(window: 1, before: dragged, after: left)

        XCTAssertEqual(memory.original(of: 1), dragged)
        XCTAssertNil(memory.original(of: 2))
    }

    func testAlertsAreNotRepeatedWhileTheProblemLastsOrFlaps() {
        let start = Date(timeIntervalSince1970: 0)
        var throttle = AlertThrottle()

        XCTAssertTrue(throttle.shouldNotify("pressure", isActive: true, isCleared: false, at: start))
        XCTAssertFalse(throttle.shouldNotify("pressure", isActive: true, isCleared: false, at: start.addingTimeInterval(7_200)))
        XCTAssertFalse(throttle.shouldNotify("pressure", isActive: false, isCleared: true, at: start.addingTimeInterval(7_300)))
        XCTAssertTrue(throttle.shouldNotify("pressure", isActive: true, isCleared: false, at: start.addingTimeInterval(7_400)))
        XCTAssertFalse(throttle.shouldNotify("pressure", isActive: false, isCleared: true, at: start.addingTimeInterval(7_500)))
        XCTAssertFalse(throttle.shouldNotify("pressure", isActive: true, isCleared: false, at: start.addingTimeInterval(7_600)))
        XCTAssertTrue(throttle.shouldNotify("pressure", isActive: true, isCleared: false, at: start.addingTimeInterval(11_100)))
    }

    func testMonitorSamplesOnlyAsOftenAsSomeoneIsLooking() {
        XCTAssertEqual(SystemMonitorModule.sampleInterval(refreshSeconds: 15, isShown: true, hasAlerts: false), 15)
        XCTAssertEqual(SystemMonitorModule.sampleInterval(refreshSeconds: 15, isShown: false, hasAlerts: true), 60)
        XCTAssertNil(SystemMonitorModule.sampleInterval(refreshSeconds: 15, isShown: false, hasAlerts: false))
    }
}
