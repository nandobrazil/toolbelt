import AppKit

protocol ToolbeltModule: AnyObject {
    var identifier: String { get }
    var title: String { get }
    var summary: String { get }
    var symbolName: String { get }
    var requiresAccessibility: Bool { get }
    func start()
    func stop()
    func settingsDidChange()
    func menuItems() -> [NSMenuItem]
}

extension ToolbeltModule {
    var requiresAccessibility: Bool { false }
    func settingsDidChange() {}
    func menuItems() -> [NSMenuItem] { [] }
}

enum AppPaths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("Toolbelt", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()
}

enum PythonRuntime {
    private static let selectedDeveloperDirectory = "/var/db/xcode_select_link"
    private static let defaultDeveloperDirectories = [
        "/Library/Developer/CommandLineTools",
        "/Applications/Xcode.app/Contents/Developer"
    ]

    static var isAvailable: Bool {
        ([selectedDeveloperDirectory] + defaultDeveloperDirectories).contains {
            FileManager.default.isExecutableFile(atPath: $0 + "/usr/bin/python3")
        }
    }

    static func requestInstallation() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        process.arguments = ["--install"]
        do {
            try process.run()
        } catch {
            NSLog("Toolbelt: cannot request the command line tools: \(error.localizedDescription)")
        }
    }
}

enum CommandLineToolError: LocalizedError {
    case pythonMissing
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .pythonMissing: return String(localized: "Faltam as Ferramentas de Linha de Comando da Apple, que trazem o Python usado aqui.")
        case .failed(let details): return details
        }
    }
}

enum CommandLineTool {
    static func run(
        _ name: String,
        arguments: [String],
        environment: [String: String] = [:],
        completion: @escaping (Result<Data, CommandLineToolError>) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runSynchronously(name, arguments: arguments, environment: environment)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private static func runSynchronously(_ name: String, arguments: [String], environment: [String: String]) -> Result<Data, CommandLineToolError> {
        guard PythonRuntime.isAvailable else { return .failure(.pythonMissing) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path(name))
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, added in added }
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        do {
            try process.run()
        } catch {
            return .failure(.failed(error.localizedDescription))
        }
        var errorData = Data()
        let errorReader = DispatchGroup()
        DispatchQueue.global(qos: .userInitiated).async(group: errorReader) {
            errorData = errors.fileHandleForReading.readDataToEndOfFile()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        errorReader.wait()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let details = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            NSLog("Toolbelt: \(name) \(arguments.first ?? "") exited with \(process.terminationStatus): \(details)")
            return .failure(.failed(details.components(separatedBy: .newlines).last ?? ""))
        }
        return .success(data)
    }

    static func path(_ name: String) -> String {
        let installed = NSString(string: "~/.local/bin/\(name)").expandingTildeInPath
        if FileManager.default.isExecutableFile(atPath: installed) {
            return installed
        }
        return Bundle.main.resourceURL?.appendingPathComponent("bin/\(name)").path ?? installed
    }

    static func shellCommand(_ name: String) -> String {
        "'" + path(name).replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum AccessibilityPermission {
    private static let changeNotification = Notification.Name("com.apple.accessibility.api")
    private static let changeSettleDelays: [TimeInterval] = [0.3, 1.5]
    private static let messagingTimeout: Float = 1

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func limitMessagingTime() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    static func observeChanges(_ handler: @escaping () -> Void) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(forName: changeNotification, object: nil, queue: .main) { _ in
            for delay in changeSettleDelays {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: handler)
            }
        }
    }

    static func requestIfNeeded() {
        guard !isTrusted else { return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(runHandler), keyEquivalent: keyEquivalent)
        target = self
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc private func runHandler() {
        handler()
    }
}

func disabledMenuItem(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
}

func sectionHeader(_ title: String) -> NSMenuItem {
    if #available(macOS 14.0, *) {
        return NSMenuItem.sectionHeader(title: title)
    }
    return disabledMenuItem(title)
}
