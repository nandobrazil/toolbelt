import XCTest
@testable import Toolbelt

final class ClaudeAccountFilesTests: XCTestCase {
    private var home = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("toolbelt-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: home)
    }

    func testClaudeCodeIsDetectedOnlyWhenItsFilesExist() throws {
        XCTAssertFalse(ClaudeAccountFiles(home: home).isClaudeCodeInstalled)

        try write("{}", to: ".claude.json")

        XCTAssertTrue(ClaudeAccountFiles(home: home).isClaudeCodeInstalled)
    }

    func testReportWithoutRegistryHasOnlyThePrimaryAccount() throws {
        try write(state(email: "you@example.com", fiveHour: 21.6), to: ".claude.json")

        let report = ClaudeAccountFiles(home: home).report(includingLatestSession: false)

        XCTAssertEqual(report.accounts.map(\.account), ["1"])
        XCTAssertEqual(report.activeAccount?.email, "you@example.com")
        XCTAssertEqual(report.activeAccount?.fiveHour.percent, 22)
        XCTAssertTrue(report.activeAccount?.primary == true)
    }

    func testReportFollowsTheRegistryAndTheActiveFile() throws {
        try writeTwoAccounts()
        try write("2\n", to: ".config/claude-accounts/active")

        let report = ClaudeAccountFiles(home: home).report(includingLatestSession: false)

        XCTAssertEqual(report.accounts.map(\.account), ["1", "2"])
        XCTAssertEqual(report.activeAccount?.account, "2")
        XCTAssertEqual(report.activeAccount?.label, "work")
        XCTAssertEqual(report.activeAccount?.email, "you@company.com")
    }

    func testActivatingAnAccountIsVisibleInTheNextReport() throws {
        try writeTwoAccounts()
        let files = ClaudeAccountFiles(home: home)

        files.activate("2")

        XCTAssertEqual(files.report(includingLatestSession: false).activeAccount?.account, "2")
    }

    func testUnknownUsageShapesDoNotHideTheAccount() throws {
        let odd = """
        {"oauthAccount":{"emailAddress":"you@example.com"},"cachedUsageUtilization":{"utilization":{"five_hour":null,"seven_day":{"utilization":"soon"},"extra":[1]},"fetchedAtMs":"now"}}
        """
        try write(odd, to: ".claude.json")

        let account = ClaudeAccountFiles(home: home).report(includingLatestSession: false).activeAccount

        XCTAssertEqual(account?.email, "you@example.com")
        XCTAssertNil(account?.fiveHour.percent)
        XCTAssertNil(account?.sevenDay.percent)
    }

    func testLatestSessionComesFromTheNewestTranscript() throws {
        try write("{\"type\":\"summary\"}\n{\"cwd\":\"/tmp/old\"}\n", to: ".claude/projects/a/old.jsonl")
        try write("not json\n{\"cwd\":\"/tmp/new\"}\n", to: ".claude/projects/b/new.jsonl")
        let past = Date(timeIntervalSinceNow: -3_600)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: home.appendingPathComponent(".claude/projects/a/old.jsonl").path)

        let session = ClaudeAccountFiles(home: home).report(includingLatestSession: true).latestSession

        XCTAssertEqual(session, ClaudeSession(identifier: "new", workingDirectory: "/tmp/new"))
    }

    func testExpiredUsageWindowReadsAsZero() {
        XCTAssertEqual(ClaudeUsageWindow(percent: 80, resetsAt: "2020-01-01T00:00:00+00:00").currentPercent, 0)
        XCTAssertEqual(ClaudeUsageWindow(percent: 80, resetsAt: nil).currentPercent, 80)
    }

    private func writeTwoAccounts() throws {
        let second = home.appendingPathComponent(".claude-2").path
        let registry = """
        {"accounts":[{"id":"1","dir":"\(home.appendingPathComponent(".claude").path)","alias":""},{"id":"2","dir":"\(second)","alias":"work"}]}
        """
        try write(registry, to: ".config/claude-accounts/accounts.json")
        try write(state(email: "you@example.com", fiveHour: 10), to: ".claude.json")
        try write(state(email: "you@company.com", fiveHour: 20), to: ".claude-2/.claude.json")
    }

    private func state(email: String, fiveHour: Double) -> String {
        """
        {"oauthAccount":{"emailAddress":"\(email)"},"cachedUsageUtilization":{"utilization":{"five_hour":{"utilization":\(fiveHour),"resets_at":"2099-01-01T00:00:00+00:00"}},"fetchedAtMs":1}}
        """
    }

    private func write(_ text: String, to path: String) throws {
        let url = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
