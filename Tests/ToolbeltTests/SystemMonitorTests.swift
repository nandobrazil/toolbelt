import XCTest
@testable import Toolbelt

final class SystemMonitorTests: XCTestCase {
    private let megabyte: UInt64 = 1_048_576
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testHistoryKeepsRecentDetailAndThinsOutOldPoints() {
        var history = MetricsHistory()
        for second in stride(from: 0, through: 3_600, by: 2) {
            history.append(point(at: TimeInterval(second)))
        }

        let now = start.addingTimeInterval(3_600)
        XCTAssertTrue(history.points(in: .fiveMinutes, now: now).count >= 150)
        XCTAssertTrue(history.points.count < 450)
        XCTAssertEqual(history.points.first?.date, start)
        XCTAssertEqual(history.points.last?.date, now)
    }

    func testHistoryForgetsPointsOlderThanItsLifetime() {
        var history = MetricsHistory()
        history.append(point(at: 0))
        history.append(point(at: MetricsHistory.lifetime + 1))

        XCTAssertEqual(history.points.count, 1)
    }

    func testChartBreaksTheLineWhereTheMacWasAsleep() {
        let geometry = SeriesGeometry(start: start, end: start.addingTimeInterval(1_000), size: CGSize(width: 100, height: 50))
        let points = [0, 60, 120, 900, 960].map { point(at: $0) }

        let segments = geometry.segments(points, value: \.memoryRatio)

        XCTAssertEqual(segments.map(\.count), [3, 2])
        XCTAssertEqual(geometry.nearest(to: 91, in: points)?.date, points[3].date)
    }

    func testProcessorUsageComparesTwoReadings() {
        let before = ProcessorTicks(busy: 100, total: 1_000)

        XCTAssertEqual(ProcessorTicks(busy: 150, total: 1_200).usage(since: before), 0.25)
        XCTAssertNil(ProcessorTicks(busy: 101, total: 1_010).usage(since: before))
        XCTAssertNil(ProcessorTicks(busy: 10, total: 20).usage(since: before))
    }

    func testHelpersAreAddedToTheAppThatOwnsThem() {
        let samples = [
            ProcessSample(processIdentifier: 10, owner: 10, footprint: 100, cpuNanoseconds: 50),
            ProcessSample(processIdentifier: 11, owner: 10, footprint: 300, cpuNanoseconds: 90),
            ProcessSample(processIdentifier: 20, owner: 20, footprint: 70, cpuNanoseconds: 5)
        ]

        let groups = ProcessSampler.groups(samples, since: [10: 20, 11: 90])

        XCTAssertEqual(groups[10], UsageGroup(footprint: 400, cpuNanoseconds: 30, members: [10, 11]))
        XCTAssertEqual(groups[20], UsageGroup(footprint: 70, cpuNanoseconds: 0, members: [20]))
    }

    func testOnlyIdleAppsAreSuggested() {
        let usages = [
            usage(1, megabytes: 900),
            usage(2, megabytes: 900),
            usage(3, megabytes: 900),
            usage(4, megabytes: 900, cpuRatio: 0.3),
            usage(5, megabytes: 20),
            usage(6, megabytes: 900, isRegular: false),
            usage(7, megabytes: 900, canQuit: false),
            usage(8, megabytes: 900),
            usage(9, megabytes: 900, runsOtherPrograms: true)
        ]

        let idle = MemoryRelief.idleApps(among: usages, frontmost: 2, audible: [3]) { $0 == 8 ? 60 : 7_200 }

        XCTAssertEqual(idle.map(\.id), [1])
    }

    func testProgramsOutsideTheAppBundleCountAsOtherPrograms() {
        let terminal = "/System/Applications/Utilities/Terminal.app"

        XCTAssertTrue(AppUsageSampler.isOutside("/bin/zsh", bundlePath: terminal))
        XCTAssertTrue(AppUsageSampler.isOutside("/opt/homebrew/bin/node", bundlePath: terminal))
        XCTAssertFalse(AppUsageSampler.isOutside(terminal + "/Contents/MacOS/Terminal", bundlePath: terminal))
        XCTAssertFalse(AppUsageSampler.isOutside("/System/Library/Frameworks/WebKit.framework/WebContent", bundlePath: "/Applications/Notes.app"))
    }

    func testHeaviestAppIsHighlightedOnlyWhenItWeighsOnTheMac() {
        let total = 16_384 * megabyte

        XCTAssertEqual(MemoryRelief.heaviestApp(among: [usage(1, megabytes: 900), usage(2, megabytes: 5_000)], memoryTotal: total)?.id, 2)
        XCTAssertNil(MemoryRelief.heaviestApp(among: [usage(1, megabytes: 900)], memoryTotal: total))
        XCTAssertNil(MemoryRelief.heaviestApp(among: [usage(1, megabytes: 9_000, canQuit: false)], memoryTotal: total))
    }

    func testReliefNeverClaimsMoreThanWhatWasFreed() {
        let gigabyte = 1_024 * megabyte

        guard case .waiting = MonitorModel.status(after: .stillOpen(["Notes"]), usedBefore: 9 * gigabyte, usedAfter: 5 * gigabyte) else {
            return XCTFail("an app that is still open is not a success")
        }
        let unchanged = MonitorModel.status(after: .finished, usedBefore: 5 * gigabyte, usedAfter: 6 * gigabyte)
        let freed = MonitorModel.status(after: .finished, usedBefore: 9 * gigabyte, usedAfter: 5 * gigabyte)
        guard case .finished(let unchangedMessage) = unchanged, case .finished(let freedMessage) = freed else {
            return XCTFail("finished actions report the result")
        }
        XCTAssertFalse(unchangedMessage.contains("GB"))
        XCTAssertTrue(freedMessage.contains(ByteFormat.memory(4 * gigabyte)))
    }

    func testReadingEveryAppIsCheap() {
        let sampler = AppUsageSampler()
        let usages = sampler.sample()
        let began = ProcessInfo.processInfo.systemUptime
        _ = sampler.sample()

        XCTAssertFalse(usages.isEmpty)
        XCTAssertTrue(ProcessInfo.processInfo.systemUptime - began < 1)
    }

    func testMonitorSamplesFastOnlyWhileItIsVisible() {
        XCTAssertEqual(SystemMonitorModule.sampleInterval(refreshSeconds: 30, isShown: false, hasAlerts: false, isLive: true), 2)
        XCTAssertEqual(SystemMonitorModule.sampleInterval(refreshSeconds: 30, isShown: true, hasAlerts: true), 30)
        XCTAssertNil(SystemMonitorModule.sampleInterval(refreshSeconds: 30, isShown: false, hasAlerts: false))
    }

    private func point(at offset: TimeInterval) -> MetricsPoint {
        MetricsPoint(date: start.addingTimeInterval(offset), memoryRatio: 0.5, cpuRatio: 0.2, swapUsed: 0, pressureLevel: 1)
    }

    private func usage(_ id: pid_t, megabytes: UInt64, cpuRatio: Double = 0, isRegular: Bool = true, canQuit: Bool = true, runsOtherPrograms: Bool = false) -> AppUsage {
        AppUsage(
            id: id, name: "App \(id)", icon: nil, bundleURL: nil, footprint: megabytes * megabyte, cpuRatio: cpuRatio,
            processCount: 1, isRegularApplication: isRegular, canQuit: canQuit, runsOtherPrograms: runsOtherPrograms
        )
    }
}
