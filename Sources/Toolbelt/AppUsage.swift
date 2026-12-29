import AppKit

struct ProcessSample: Equatable {
    let processIdentifier: pid_t
    let owner: pid_t
    let footprint: UInt64
    let cpuNanoseconds: UInt64
}

struct AppUsage: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    let bundleURL: URL?
    let footprint: UInt64
    let cpuRatio: Double?
    let processCount: Int
    let isRegularApplication: Bool
    let canQuit: Bool
    var runsOtherPrograms = false
}

struct UsageGroup: Equatable {
    var footprint: UInt64 = 0
    var cpuNanoseconds: UInt64 = 0
    var members: [pid_t] = []
}

enum ProcessSampler {
    private typealias ResponsibleProcess = @convention(c) (pid_t) -> pid_t

    private static let responsibleProcess: ResponsibleProcess? = {
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(defaultHandle, "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: ResponsibleProcess.self)
    }()

    private static let timebase: mach_timebase_info_data_t = {
        var information = mach_timebase_info_data_t()
        mach_timebase_info(&information)
        return information
    }()

    static func samples() -> [ProcessSample] {
        processIdentifiers().compactMap { identifier in
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(identifier, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { return nil }
            let ticks = usage.ri_user_time &+ usage.ri_system_time
            return ProcessSample(
                processIdentifier: identifier,
                owner: owner(of: identifier),
                footprint: usage.ri_phys_footprint,
                cpuNanoseconds: ticks &* UInt64(timebase.numer) / UInt64(max(timebase.denom, 1))
            )
        }
    }

    static func owner(of identifier: pid_t) -> pid_t {
        guard let responsible = responsibleProcess?(identifier), responsible > 0 else { return identifier }
        return responsible
    }

    static func name(of identifier: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        proc_name(identifier, &buffer, UInt32(buffer.count))
        let name = String(cString: buffer)
        return name.isEmpty ? "pid \(identifier)" : name
    }

    static func executablePath(of identifier: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        return proc_pidpath(identifier, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    static func groups(_ samples: [ProcessSample], since previous: [pid_t: UInt64]) -> [pid_t: UsageGroup] {
        samples.reduce(into: [:]) { groups, sample in
            var group = groups[sample.owner] ?? UsageGroup()
            group.footprint += sample.footprint
            group.members.append(sample.processIdentifier)
            if let before = previous[sample.processIdentifier], sample.cpuNanoseconds > before {
                group.cpuNanoseconds += sample.cpuNanoseconds - before
            }
            groups[sample.owner] = group
        }
    }

    private static func processIdentifiers() -> [pid_t] {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        var identifiers = [pid_t](repeating: 0, count: capacity)
        let count = proc_listallpids(&identifiers, Int32(capacity * MemoryLayout<pid_t>.size))
        return identifiers.prefix(max(Int(count), 0)).filter { $0 > 0 }
    }
}

final class AppUsageSampler {
    private static let protectedLocation = "/System/Library/"
    private static let systemLocations = ["/System/", "/Library/Apple/"]
    private static let minimumInterval: TimeInterval = 0.5

    private var previousProcessorTimes: [pid_t: UInt64] = [:]
    private var previousUptime: TimeInterval?
    private var icons: [URL: NSImage] = [:]

    func reset() {
        previousProcessorTimes = [:]
        previousUptime = nil
    }

    func sample() -> [AppUsage] {
        let uptime = ProcessInfo.processInfo.systemUptime
        let samples = ProcessSampler.samples()
        let elapsed = previousUptime.map { uptime - $0 }.flatMap { $0 >= Self.minimumInterval ? $0 : nil }
        let groups = ProcessSampler.groups(samples, since: previousProcessorTimes)
        previousProcessorTimes = Dictionary(samples.map { ($0.processIdentifier, $0.cpuNanoseconds) }, uniquingKeysWith: { first, _ in first })
        previousUptime = uptime

        let applications = Dictionary(
            NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let capacity = elapsed.map { $0 * 1_000_000_000 * Double(ProcessInfo.processInfo.activeProcessorCount) }
        return groups
            .map { owner, group in
                usage(
                    of: owner,
                    group: group,
                    application: Self.application(representing: owner, members: group.members, among: applications),
                    cpuRatio: capacity.map { min(Double(group.cpuNanoseconds) / $0, 1) }
                )
            }
            .sorted { $0.footprint > $1.footprint }
    }

    private static func application(
        representing owner: pid_t,
        members: [pid_t],
        among applications: [pid_t: NSRunningApplication]
    ) -> NSRunningApplication? {
        if let application = applications[owner] {
            return application
        }
        guard let ownerPath = ProcessSampler.executablePath(of: owner) else { return nil }
        return members.lazy.compactMap { applications[$0] }.first { application in
            guard let bundlePath = application.bundleURL?.path else { return false }
            return ownerPath.hasPrefix(bundlePath + "/")
        }
    }

    private func usage(of owner: pid_t, group: UsageGroup, application: NSRunningApplication?, cpuRatio: Double?) -> AppUsage {
        let isRegular = application?.activationPolicy == .regular
        let canQuit = application.map(Self.canQuit) ?? false
        return AppUsage(
            id: application?.processIdentifier ?? owner,
            name: application?.localizedName ?? ProcessSampler.name(of: owner),
            icon: application.flatMap(icon),
            bundleURL: application?.bundleURL,
            footprint: group.footprint,
            cpuRatio: cpuRatio,
            processCount: group.members.count,
            isRegularApplication: isRegular,
            canQuit: canQuit,
            runsOtherPrograms: isRegular && canQuit && Self.runsOtherPrograms(application, members: group.members)
        )
    }

    private func icon(of application: NSRunningApplication) -> NSImage? {
        guard let url = application.bundleURL else { return application.icon }
        if let icon = icons[url] {
            return icon
        }
        let icon = application.icon
        icons[url] = icon
        return icon
    }

    private static func runsOtherPrograms(_ application: NSRunningApplication?, members: [pid_t]) -> Bool {
        guard let bundlePath = application?.bundleURL?.path else { return false }
        return members.contains { member in
            guard let path = ProcessSampler.executablePath(of: member) else { return false }
            return isOutside(path, bundlePath: bundlePath)
        }
    }

    static func isOutside(_ path: String, bundlePath: String) -> Bool {
        !path.hasPrefix(bundlePath + "/") && !systemLocations.contains { path.hasPrefix($0) }
    }

    private static func canQuit(_ application: NSRunningApplication) -> Bool {
        guard application.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              application.activationPolicy != .prohibited,
              let path = application.bundleURL?.path else { return false }
        return !path.hasPrefix(protectedLocation)
    }
}
