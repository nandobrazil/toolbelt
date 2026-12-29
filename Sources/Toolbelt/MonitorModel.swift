import AppKit
import Combine

enum UsageOrder: String, CaseIterable, Identifiable {
    case memory
    case processor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .memory: return String(localized: "Memória")
        case .processor: return "CPU"
        }
    }
}

enum ReliefStatus: Equatable {
    case idle
    case working(String)
    case finished(String)
    case waiting(String)
}

final class MonitorModel: ObservableObject {
    static let reliefSettleDelay: TimeInterval = 2.5
    private static let noticeableRelief: UInt64 = 100 * 1_048_576

    @Published var snapshot = SystemSnapshot()
    @Published var points: [MetricsPoint] = []
    @Published var now = Date()
    @Published var usages: [AppUsage] = []
    @Published var idleApps: [IdleApp] = []
    @Published var keptIdleApps: Set<pid_t> = []
    @Published var range: MetricsRange = .oneHour
    @Published var order: UsageOrder = .memory
    @Published var showsAllApps = false
    @Published var reliefStatus: ReliefStatus = .idle

    var requestSample: () -> Void = {}
    var purgeFileCache: (@escaping (Bool) -> Void) -> Void = FileCacheCleaner.purge

    var visiblePoints: [MetricsPoint] {
        let start = now.addingTimeInterval(-range.duration)
        return points.filter { $0.date >= start }
    }

    var orderedUsages: [AppUsage] {
        switch order {
        case .memory: return usages
        case .processor: return usages.sorted { ($0.cpuRatio ?? 0) > ($1.cpuRatio ?? 0) }
        }
    }

    var heaviestApp: AppUsage? {
        MemoryRelief.heaviestApp(among: usages, memoryTotal: snapshot.memoryTotal)
    }

    var selectedIdleApps: [IdleApp] {
        idleApps.filter { !keptIdleApps.contains($0.id) }
    }

    var isWorking: Bool {
        if case .working = reliefStatus { return true }
        return false
    }

    func quit(_ targets: [AppUsage], force: Bool = false) {
        guard !targets.isEmpty, !isWorking else { return }
        let names = Self.listed(targets.map(\.name))
        begin(String(localized: "Encerrando \(names)…")) { finish in
            AppTerminator.quit(targets, force: force, completion: finish)
        }
    }

    func reopen(_ target: AppUsage) {
        guard !isWorking else { return }
        begin(String(localized: "Reabrindo \(target.name)…")) { finish in
            AppTerminator.reopen(target, completion: finish)
        }
    }

    func emptyFileCache() {
        guard !isWorking else { return }
        let cachedBefore = snapshot.memoryCached
        reliefStatus = .working(String(localized: "Esvaziando o cache de arquivos…"))
        purgeFileCache { [weak self] succeeded in
            guard let self else { return }
            guard succeeded else {
                self.reliefStatus = .waiting(String(localized: "O cache não foi esvaziado: o macOS pede a senha de administrador."))
                return
            }
            self.requestSample()
            let released = Self.difference(cachedBefore, self.snapshot.memoryCached)
            self.reliefStatus = .finished(String(localized: "Cache esvaziado: \(ByteFormat.memory(released)) devolvidos ao macOS."))
        }
    }

    private func begin(_ message: String, action: (@escaping (AppTerminator.Outcome) -> Void) -> Void) {
        let usedBefore = snapshot.memoryUsed
        reliefStatus = .working(message)
        action { [weak self] outcome in
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.reliefSettleDelay) {
                self?.finish(outcome, usedBefore: usedBefore)
            }
        }
    }

    private func finish(_ outcome: AppTerminator.Outcome, usedBefore: UInt64) {
        requestSample()
        reliefStatus = Self.status(after: outcome, usedBefore: usedBefore, usedAfter: snapshot.memoryUsed)
    }

    static func status(after outcome: AppTerminator.Outcome, usedBefore: UInt64, usedAfter: UInt64) -> ReliefStatus {
        if case .stillOpen(let names) = outcome {
            return .waiting(String(localized: "\(listed(names)) continua aberto. Pode estar esperando você salvar algo."))
        }
        let released = difference(usedBefore, usedAfter)
        guard released >= noticeableRelief else {
            return .finished(String(localized: "Pronto. A memória em uso quase não mudou."))
        }
        return .finished(String(localized: "\(ByteFormat.memory(released)) liberados. Em uso agora: \(ByteFormat.memory(usedAfter))."))
    }

    private static func difference(_ before: UInt64, _ after: UInt64) -> UInt64 {
        before > after ? before - after : 0
    }

    private static func listed(_ names: [String]) -> String {
        ListFormatter.localizedString(byJoining: names)
    }
}
