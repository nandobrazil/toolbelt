import Foundation

struct ClaudeUsageWindow: Equatable {
    let percent: Int?
    let resetsAt: String?

    var resetDate: Date? {
        resetsAt.flatMap(Self.parseDate)
    }

    var currentPercent: Int? {
        if let resetDate, resetDate <= Date() {
            return 0
        }
        return percent
    }

    static func parseDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }
}

struct ClaudeAccountSummary: Identifiable, Equatable {
    let account: String
    let alias: String
    let label: String
    let primary: Bool
    let active: Bool
    let configured: Bool
    let configDir: String
    let email: String?
    let fiveHour: ClaudeUsageWindow
    let sevenDay: ClaudeUsageWindow
    let usageFetchedAtMs: Double?

    var id: String { account }

    var emailOrPlaceholder: String { email ?? String(localized: "sem login") }

    var shortName: String {
        if !alias.isEmpty {
            return alias
        }
        if let email, let localPart = email.split(separator: "@").first {
            return String(localPart)
        }
        return label
    }
}

struct ClaudeSession: Equatable {
    let identifier: String
    let workingDirectory: String
}

struct ClaudeStatusReport: Equatable {
    var accounts: [ClaudeAccountSummary] = []
    var latestSession: ClaudeSession?

    var activeAccount: ClaudeAccountSummary? { accounts.first { $0.active } }
}

struct ClaudeAccountFiles {
    private struct Registry: Decodable {
        struct Account: Decodable {
            let id: String
            let dir: String
            let alias: String?
        }

        let accounts: [Account]
    }

    private struct AccountState: Decodable {
        struct Login: Decodable {
            let emailAddress: String?
        }

        struct UsageCache: Decodable {
            let utilization: [String: Window]?
            let fetchedAtMs: Double?

            private enum CodingKeys: String, CodingKey {
                case utilization
                case fetchedAtMs
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                fetchedAtMs = try? container.decodeIfPresent(Double.self, forKey: .fetchedAtMs)
                let windows = try? container.decodeIfPresent([String: LenientWindow].self, forKey: .utilization)
                utilization = windows?.compactMapValues(\.value)
            }
        }

        struct Window: Decodable {
            let utilization: Double?
            let resets_at: String?
        }

        struct LenientWindow: Decodable {
            let value: Window?

            init(from decoder: Decoder) throws {
                value = try? Window(from: decoder)
            }
        }

        let oauthAccount: Login?
        let cachedUsageUtilization: UsageCache?
    }

    private struct SessionLine: Decodable {
        let cwd: String?
    }

    private static let legacyIdentifiers = ["a": "1", "b": "2"]
    private static let sessionHeadBytes = 262_144

    let home: URL

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    private var primaryDirectory: URL { home.appendingPathComponent(".claude", isDirectory: true) }
    private var stateDirectory: URL { home.appendingPathComponent(".config/claude-accounts", isDirectory: true) }
    private var registryFile: URL { stateDirectory.appendingPathComponent("accounts.json") }
    private var activeFile: URL { stateDirectory.appendingPathComponent("active") }

    var isClaudeCodeInstalled: Bool {
        FileManager.default.fileExists(atPath: primaryDirectory.path)
            || FileManager.default.fileExists(atPath: home.appendingPathComponent(".claude.json").path)
    }

    func watchedPaths(for accounts: [ClaudeAccountSummary]) -> Set<String> {
        Set([registryFile.path, activeFile.path] + accounts.map { stateFile(directory: $0.configDir).path })
    }

    func report(includingLatestSession: Bool) -> ClaudeStatusReport {
        let registered = registeredAccounts()
        let activeIdentifier = activeIdentifier(among: registered)
        return ClaudeStatusReport(
            accounts: registered.map { summary(of: $0, isActive: $0.id == activeIdentifier) },
            latestSession: includingLatestSession ? latestSession() : nil
        )
    }

    func activate(_ account: String) {
        do {
            try FileManager.default.createDirectory(at: stateDirectory, withIntermediateDirectories: true)
            try Data("\(account)\n".utf8).write(to: activeFile, options: .atomic)
        } catch {
            NSLog("Toolbelt: cannot switch the Claude account: \(error.localizedDescription)")
        }
    }

    private func registeredAccounts() -> [Registry.Account] {
        if let data = try? Data(contentsOf: registryFile),
           let registry = try? JSONDecoder().decode(Registry.self, from: data), !registry.accounts.isEmpty {
            return registry.accounts
        }
        return [Registry.Account(id: "1", dir: primaryDirectory.path, alias: nil)]
    }

    private func activeIdentifier(among accounts: [Registry.Account]) -> String? {
        let stored = (try? String(contentsOf: activeFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "1"
        let identifier = Self.legacyIdentifiers[stored] ?? stored
        return accounts.contains { $0.id == identifier } ? identifier : accounts.first?.id
    }

    private func stateFile(directory: String) -> URL {
        isPrimary(directory)
            ? home.appendingPathComponent(".claude.json")
            : URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(".claude.json")
    }

    private func isPrimary(_ directory: String) -> Bool {
        URL(fileURLWithPath: directory).standardizedFileURL.path == primaryDirectory.standardizedFileURL.path
    }

    private func summary(of account: Registry.Account, isActive: Bool) -> ClaudeAccountSummary {
        let state = (try? Data(contentsOf: stateFile(directory: account.dir)))
            .flatMap { try? JSONDecoder().decode(AccountState.self, from: $0) }
        let usage = state?.cachedUsageUtilization?.utilization ?? [:]
        func window(_ key: String) -> ClaudeUsageWindow {
            ClaudeUsageWindow(percent: usage[key]?.utilization.map { Int($0.rounded()) }, resetsAt: usage[key]?.resets_at)
        }
        let alias = account.alias ?? ""
        return ClaudeAccountSummary(
            account: account.id,
            alias: alias,
            label: alias.isEmpty ? String(localized: "Conta \(account.id)") : alias,
            primary: isPrimary(account.dir),
            active: isActive,
            configured: FileManager.default.fileExists(atPath: account.dir),
            configDir: account.dir,
            email: state?.oauthAccount?.emailAddress,
            fiveHour: window("five_hour"),
            sevenDay: window("seven_day"),
            usageFetchedAtMs: state?.cachedUsageUtilization?.fetchedAtMs
        )
    }

    private func latestSession() -> ClaudeSession? {
        let fileManager = FileManager.default
        let projects = primaryDirectory.appendingPathComponent("projects", isDirectory: true)
        let folders = (try? fileManager.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? []
        let newest = folders
            .flatMap { (try? fileManager.contentsOfDirectory(at: $0, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] }
            .filter { $0.pathExtension == "jsonl" }
            .compactMap { file -> (file: URL, modifiedAt: Date)? in
                let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                return values?.contentModificationDate.map { (file, $0) }
            }
            .max { $0.modifiedAt < $1.modifiedAt }
        guard let newest, let workingDirectory = workingDirectory(of: newest.file) else { return nil }
        return ClaudeSession(identifier: newest.file.deletingPathExtension().lastPathComponent, workingDirectory: workingDirectory)
    }

    private func workingDirectory(of transcript: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: transcript) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: Self.sessionHeadBytes)) ?? Data()
        let decoder = JSONDecoder()
        for line in head.split(separator: 0x0A) {
            if let cwd = (try? decoder.decode(SessionLine.self, from: line))?.cwd {
                return cwd
            }
        }
        return nil
    }
}
