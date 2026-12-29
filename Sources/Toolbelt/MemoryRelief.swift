import AppKit
import CoreAudio

struct IdleApp: Identifiable {
    let usage: AppUsage
    let idleTime: TimeInterval

    var id: pid_t { usage.id }
}

final class AppActivityTracker {
    private var lastActivity: [pid_t: Date] = [:]
    private var observers: [NSObjectProtocol] = []
    private var trackingStart = Date()

    func start() {
        guard observers.isEmpty else { return }
        trackingStart = Date()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.lastActivity[application.processIdentifier] = Date()
            })
        }
        observers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.lastActivity[application.processIdentifier] = nil
        })
    }

    func stop() {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        lastActivity.removeAll()
    }

    func idleTime(of processIdentifier: pid_t, now: Date) -> TimeInterval {
        let launchDate = NSRunningApplication(processIdentifier: processIdentifier)?.launchDate ?? trackingStart
        let reference = lastActivity[processIdentifier] ?? max(launchDate, trackingStart)
        return max(now.timeIntervalSince(reference), 0)
    }
}

enum MemoryRelief {
    static let minimumIdleTime: TimeInterval = 30 * 60
    static let minimumIdleFootprint: UInt64 = 150 * 1_048_576
    static let heavyShare = 0.25
    private static let busyRatio = 0.02

    static func idleApps(
        among usages: [AppUsage],
        frontmost: pid_t?,
        audible: Set<pid_t>,
        idleTime: (pid_t) -> TimeInterval
    ) -> [IdleApp] {
        usages.compactMap { usage in
            guard usage.isRegularApplication, usage.canQuit, !usage.runsOtherPrograms,
                  usage.id != frontmost, !audible.contains(usage.id),
                  usage.footprint >= minimumIdleFootprint,
                  (usage.cpuRatio ?? 0) < busyRatio else { return nil }
            let idle = idleTime(usage.id)
            return idle >= minimumIdleTime ? IdleApp(usage: usage, idleTime: idle) : nil
        }
    }

    static func heaviestApp(among usages: [AppUsage], memoryTotal: UInt64) -> AppUsage? {
        guard memoryTotal > 0, let heaviest = usages.filter(\.canQuit).max(by: { $0.footprint < $1.footprint }) else { return nil }
        return Double(heaviest.footprint) >= Double(memoryTotal) * heavyShare ? heaviest : nil
    }
}

enum AudibleApplications {
    static func current() -> Set<pid_t> {
        guard #available(macOS 14.2, *) else { return [] }
        let processes = objectList(AudioObjectID(kAudioObjectSystemObject), selector: kAudioHardwarePropertyProcessObjectList)
        return Set(processes.compactMap { process in
            guard value(process, selector: kAudioProcessPropertyIsRunning, initial: UInt32(0)) == 1,
                  let identifier = value(process, selector: kAudioProcessPropertyPID, initial: pid_t(0)) else { return nil }
            return ProcessSampler.owner(of: identifier)
        })
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func objectList(_ object: AudioObjectID, selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var address = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &objects) == noErr else { return [] }
        return objects
    }

    private static func value<Value>(_ object: AudioObjectID, selector: AudioObjectPropertySelector, initial: Value) -> Value? {
        var address = address(selector)
        var size = UInt32(MemoryLayout<Value>.size)
        var value = initial
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }
}

enum AppTerminator {
    enum Outcome: Equatable {
        case finished
        case stillOpen([String])
    }

    private static let checkInterval: TimeInterval = 0.5
    private static let patience: TimeInterval = 12

    static func quit(_ usages: [AppUsage], force: Bool = false, completion: @escaping (Outcome) -> Void) {
        let applications = usages.compactMap { NSRunningApplication(processIdentifier: $0.id) }
        applications.forEach { application in
            NSLog("Toolbelt: quitting an app from the monitor, force=\(force)")
            _ = force ? application.forceTerminate() : application.terminate()
        }
        wait(for: applications, until: Date().addingTimeInterval(patience), completion: completion)
    }

    static func reopen(_ usage: AppUsage, completion: @escaping (Outcome) -> Void) {
        quit([usage]) { outcome in
            guard outcome == .finished, let url = usage.bundleURL else {
                completion(outcome)
                return
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
                if let error {
                    NSLog("Toolbelt: cannot reopen an app: \(error.localizedDescription)")
                }
                DispatchQueue.main.async { completion(.finished) }
            }
        }
    }

    private static func wait(for applications: [NSRunningApplication], until deadline: Date, completion: @escaping (Outcome) -> Void) {
        let open = applications.filter { !$0.isTerminated }
        if open.isEmpty {
            completion(.finished)
        } else if Date() >= deadline {
            completion(.stillOpen(open.map { $0.localizedName ?? "App" }))
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + checkInterval) {
                wait(for: applications, until: deadline, completion: completion)
            }
        }
    }
}

enum FileCacheCleaner {
    static func purge(completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", "do shell script \"/usr/sbin/purge\" with administrator privileges"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            var succeeded = false
            do {
                try process.run()
                process.waitUntilExit()
                succeeded = process.terminationStatus == 0
            } catch {
                NSLog("Toolbelt: cannot run purge: \(error.localizedDescription)")
            }
            DispatchQueue.main.async { completion(succeeded) }
        }
    }
}
