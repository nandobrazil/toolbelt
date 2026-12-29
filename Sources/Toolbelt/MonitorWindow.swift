import AppKit
import SwiftUI

enum MonitorTab: String, CaseIterable, Identifiable {
    case live
    case report

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return String(localized: "Agora")
        case .report: return String(localized: "Relatório")
        }
    }
}

final class MonitorSelection: ObservableObject {
    @Published var tab: MonitorTab = .live
}

struct MonitorView: View {
    @ObservedObject var selection: MonitorSelection
    @ObservedObject var model: MonitorModel
    @ObservedObject var report: SystemReportModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("", selection: $selection.tab) {
                    ForEach(MonitorTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if selection.tab == .live {
                    Picker("Período", selection: $model.range) {
                        ForEach(MetricsRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            Divider()
            switch selection.tab {
            case .live:
                ScrollView {
                    LiveMonitorView(model: model)
                        .padding(18)
                }
            case .report:
                SystemReportView(model: report)
            }
        }
        .frame(minWidth: 740, minHeight: 560)
    }
}

struct LiveMonitorView: View {
    @ObservedObject var model: MonitorModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                MemoryCard(model: model)
                ProcessorCard(model: model)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 14) {
                SwapCard(snapshot: model.snapshot)
                DiskCard(snapshot: model.snapshot)
            }
            .fixedSize(horizontal: false, vertical: true)
            ReliefCard(model: model)
            AppUsageCard(model: model)
        }
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(16)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
    }
}

private struct CardHeadline: View {
    let title: LocalizedStringKey
    let value: String
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 28, weight: .semibold))
                Text(caption)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PressureBadge: View {
    let snapshot: SystemSnapshot

    var body: some View {
        Label {
            Text("Pressão \(snapshot.pressureTitle)")
        } icon: {
            Image(systemName: snapshot.pressureLevel >= 2 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(Color(nsColor: ChartPalette.severity(pressureLevel: snapshot.pressureLevel)))
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.secondary.opacity(0.12)))
    }
}

private struct MemoryCard: View {
    @ObservedObject var model: MonitorModel

    private var parts: [BreakdownPart] {
        let snapshot = model.snapshot
        return [
            BreakdownPart(title: String(localized: "Apps"), bytes: snapshot.memoryApp, color: ChartPalette.primary),
            BreakdownPart(title: String(localized: "Fixa"), bytes: snapshot.memoryWired, color: ChartPalette.secondary),
            BreakdownPart(title: String(localized: "Comprimida"), bytes: snapshot.memoryCompressed, color: ChartPalette.tertiary),
            BreakdownPart(title: String(localized: "Cache"), bytes: snapshot.memoryCached, color: ChartPalette.context)
        ]
    }

    var body: some View {
        Card {
            HStack(alignment: .top) {
                CardHeadline(
                    title: "Memória",
                    value: ByteFormat.memory(model.snapshot.memoryUsed),
                    caption: String(localized: "de \(ByteFormat.memory(model.snapshot.memoryTotal))")
                )
                Spacer()
                PressureBadge(snapshot: model.snapshot)
            }
            TimeSeriesChart(
                points: model.visiblePoints,
                start: model.now.addingTimeInterval(-model.range.duration),
                end: model.now,
                color: ChartPalette.primary,
                summary: String(localized: "Memória em uso: \(PercentFormat.text(model.snapshot.memoryUsedRatio))"),
                value: \.memoryRatio,
                detail: { PercentFormat.text($0.memoryRatio) }
            )
            .frame(height: 132)
            BreakdownBar(parts: parts, total: model.snapshot.memoryTotal)
        }
    }
}

private struct ProcessorCard: View {
    @ObservedObject var model: MonitorModel

    private static let leaderCount = 3

    private var leaders: [AppUsage] {
        Array(model.usages.sorted { ($0.cpuRatio ?? 0) > ($1.cpuRatio ?? 0) }.prefix(Self.leaderCount))
    }

    var body: some View {
        Card {
            CardHeadline(
                title: "CPU",
                value: PercentFormat.text(model.snapshot.cpuRatio),
                caption: String(localized: "de \(ProcessInfo.processInfo.activeProcessorCount) núcleos")
            )
            TimeSeriesChart(
                points: model.visiblePoints,
                start: model.now.addingTimeInterval(-model.range.duration),
                end: model.now,
                color: ChartPalette.primary,
                summary: String(localized: "CPU em uso: \(PercentFormat.text(model.snapshot.cpuRatio))"),
                value: \.cpuRatio,
                detail: { PercentFormat.text($0.cpuRatio) }
            )
            .frame(height: 132)
            HStack(spacing: 14) {
                ForEach(leaders) { usage in
                    HStack(spacing: 5) {
                        AppIcon(usage: usage, size: 14)
                        Text(usage.name)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(PercentFormat.text(usage.cpuRatio))
                            .monospacedDigit()
                            .fixedSize()
                    }
                }
            }
            .font(.caption)
        }
    }
}

private struct SwapCard: View {
    let snapshot: SystemSnapshot

    var body: some View {
        Card {
            CardHeadline(
                title: "Swap",
                value: ByteFormat.memory(snapshot.swapUsed),
                caption: snapshot.swapTotal == 0 ? "" : String(localized: "de \(ByteFormat.memory(snapshot.swapTotal))")
            )
            RatioBar(ratio: snapshot.swapTotal == 0 ? 0 : Double(snapshot.swapUsed) / Double(snapshot.swapTotal), color: ChartPalette.primary)
            Text("Memória que foi parar no disco. Encolhe quando sobra RAM.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DiskCard: View {
    let snapshot: SystemSnapshot

    private var color: NSColor {
        if snapshot.diskFreeRatio < 0.05 {
            return ChartPalette.critical
        }
        return snapshot.diskFreeRatio < 0.1 ? ChartPalette.warning : ChartPalette.primary
    }

    var body: some View {
        Card {
            CardHeadline(
                title: "Disco",
                value: ByteFormat.storage(snapshot.diskFree),
                caption: String(localized: "livres de \(ByteFormat.storage(snapshot.diskTotal))")
            )
            RatioBar(ratio: 1 - snapshot.diskFreeRatio, color: color)
            Text("\(PercentFormat.text(1 - snapshot.diskFreeRatio)) ocupados. O Relatório mostra as pastas maiores.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct ReliefCard: View {
    @ObservedObject var model: MonitorModel
    @State private var isConfirmingQuit = false
    @State private var isConfirmingReopen = false
    @State private var isConfirmingPurge = false

    private var selectedBytes: UInt64 {
        model.selectedIdleApps.reduce(0) { $0 + $1.usage.footprint }
    }

    var body: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text("Liberar memória")
                    .font(.headline)
                Spacer()
                statusView
            }
            if let heaviest = model.heaviestApp {
                heavyRow(heaviest)
                Divider()
            }
            idleSection
            Divider()
            cacheRow
        }
        .disabled(model.isWorking)
    }

    @ViewBuilder
    private var statusView: some View {
        switch model.reliefStatus {
        case .idle:
            EmptyView()
        case .working(let message):
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(message).foregroundStyle(.secondary)
            }
            .font(.callout)
        case .finished(let message):
            Label {
                Text(message)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(nsColor: ChartPalette.good))
            }
            .font(.callout)
        case .waiting(let message):
            Label {
                Text(message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(nsColor: ChartPalette.warning))
            }
            .font(.callout)
        }
    }

    private func heavyRow(_ usage: AppUsage) -> some View {
        HStack(spacing: 10) {
            AppIcon(usage: usage, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(usage.name) usa \(ByteFormat.memory(usage.footprint)), \(PercentFormat.text(Double(usage.footprint) / Double(max(model.snapshot.memoryTotal, 1)))) da RAM")
                Text("Reabrir costuma devolver boa parte do que ficou acumulado.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Reabrir…") { isConfirmingReopen = true }
        }
        .confirmationDialog("Reabrir \(usage.name)?", isPresented: $isConfirmingReopen) {
            Button("Encerrar e abrir de novo") { model.reopen(usage) }
        } message: {
            Text("O app fecha e abre em seguida. Se houver algo sem salvar, ele pergunta antes.")
        }
    }

    @ViewBuilder
    private var idleSection: some View {
        if model.idleApps.isEmpty {
            Label("Nenhum app parado pesando agora.", systemImage: "leaf")
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Abertos sem uso")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                ForEach(model.idleApps) { idle in
                    idleRow(idle)
                }
                HStack {
                    Text("Ficam de fora o app da frente e quem está tocando som, usando a CPU ou rodando outros programas.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Encerrar \(model.selectedIdleApps.count) · até \(ByteFormat.memory(selectedBytes))") {
                        isConfirmingQuit = true
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.selectedIdleApps.isEmpty)
                }
            }
            .confirmationDialog("Encerrar os apps marcados?", isPresented: $isConfirmingQuit) {
                Button("Encerrar") { model.quit(model.selectedIdleApps.map(\.usage)) }
            } message: {
                Text(ListFormatter.localizedString(byJoining: model.selectedIdleApps.map(\.usage.name)))
            }
        }
    }

    private func idleRow(_ idle: IdleApp) -> some View {
        Toggle(isOn: Binding(
            get: { !model.keptIdleApps.contains(idle.id) },
            set: { isSelected in
                if isSelected {
                    model.keptIdleApps.remove(idle.id)
                } else {
                    model.keptIdleApps.insert(idle.id)
                }
            }
        )) {
            HStack(spacing: 8) {
                AppIcon(usage: idle.usage, size: 20)
                Text(idle.usage.name)
                Text("sem uso há \(DurationFormat.short(idle.idleTime))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(ByteFormat.memory(idle.usage.footprint))
                    .monospacedDigit()
            }
        }
        .toggleStyle(.checkbox)
    }

    private var cacheRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Cache de arquivos: \(ByteFormat.memory(model.snapshot.memoryCached))")
                Text("O macOS já devolve esse espaço sozinho quando falta memória. Esvaziar raramente deixa o Mac mais rápido.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Esvaziar…") { isConfirmingPurge = true }
        }
        .confirmationDialog("Esvaziar o cache de arquivos?", isPresented: $isConfirmingPurge) {
            Button("Esvaziar") { model.emptyFileCache() }
        } message: {
            Text("O macOS pede a senha de administrador. Os próximos arquivos abertos são lidos do disco de novo.")
        }
    }
}

private struct AppUsageCard: View {
    @ObservedObject var model: MonitorModel
    @State private var pendingAction: PendingAction?

    private static let collapsedCount = 8

    private struct PendingAction {
        let usage: AppUsage
        let isForced: Bool
        let isReopening: Bool
    }

    private var rows: [AppUsage] {
        model.showsAllApps ? model.orderedUsages : Array(model.orderedUsages.prefix(Self.collapsedCount))
    }

    private var largestFootprint: UInt64 {
        max(model.usages.first?.footprint ?? 1, 1)
    }

    var body: some View {
        Card {
            HStack {
                Text("Quem está usando")
                    .font(.headline)
                Spacer()
                Picker("Ordenar por", selection: $model.order) {
                    ForEach(UsageOrder.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            VStack(spacing: 0) {
                columnTitles
                ForEach(rows) { usage in
                    AppUsageRow(usage: usage, ratio: ratio(of: usage)) { isForced, isReopening in
                        pendingAction = PendingAction(usage: usage, isForced: isForced, isReopening: isReopening)
                    }
                }
            }
            if model.usages.count > Self.collapsedCount {
                Button(model.showsAllApps ? String(localized: "Mostrar menos") : String(localized: "Mostrar todos (\(model.usages.count))")) {
                    model.showsAllApps.toggle()
                }
                .buttonStyle(.link)
            }
        }
        .confirmationDialog(
            confirmationTitle,
            isPresented: Binding(get: { pendingAction != nil }, set: { if !$0 { pendingAction = nil } }),
            presenting: pendingAction
        ) { action in
            Button(buttonTitle(for: action), role: action.isForced ? .destructive : nil) {
                if action.isReopening {
                    model.reopen(action.usage)
                } else {
                    model.quit([action.usage], force: action.isForced)
                }
            }
        } message: { action in
            Text(action.isForced
                ? "O app fecha na hora e o que não foi salvo se perde."
                : "Se houver algo sem salvar, o app pergunta antes.")
        }
    }

    private var columnTitles: some View {
        HStack(spacing: 10) {
            Text("App")
            Spacer()
            Text("CPU")
                .frame(width: AppUsageRow.processorWidth, alignment: .trailing)
            Text("Memória")
                .frame(width: AppUsageRow.memoryWidth, alignment: .trailing)
            Color.clear
                .frame(width: AppUsageRow.actionWidth, height: 1)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, AppUsageRow.padding)
    }

    private var confirmationTitle: String {
        guard let pendingAction else { return "" }
        let name = pendingAction.usage.name
        if pendingAction.isReopening {
            return String(localized: "Reabrir \(name)?")
        }
        return pendingAction.isForced ? String(localized: "Forçar o encerramento de \(name)?") : String(localized: "Encerrar \(name)?")
    }

    private func buttonTitle(for action: PendingAction) -> String {
        if action.isReopening {
            return String(localized: "Encerrar e abrir de novo")
        }
        return action.isForced ? String(localized: "Forçar encerramento") : String(localized: "Encerrar")
    }

    private func ratio(of usage: AppUsage) -> Double {
        switch model.order {
        case .memory: return Double(usage.footprint) / Double(largestFootprint)
        case .processor: return usage.cpuRatio ?? 0
        }
    }
}

private struct AppUsageRow: View {
    static let padding: CGFloat = 6
    static let processorWidth: CGFloat = 44
    static let memoryWidth: CGFloat = 70
    static let actionWidth: CGFloat = 108

    let usage: AppUsage
    let ratio: Double
    let onAction: (_ isForced: Bool, _ isReopening: Bool) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(usage: usage, size: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(usage.name)
                    .lineLimit(1)
                Text(usage.processCount == 1 ? "1 processo" : "\(usage.processCount) processos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 190, alignment: .leading)
            RatioBar(ratio: ratio, color: ChartPalette.primary)
            Text(PercentFormat.text(usage.cpuRatio))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: Self.processorWidth, alignment: .trailing)
            Text(ByteFormat.memory(usage.footprint))
                .monospacedDigit()
                .frame(width: Self.memoryWidth, alignment: .trailing)
            actions
                .frame(width: Self.actionWidth, alignment: .trailing)
        }
        .padding(Self.padding)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(isHovered ? 0.1 : 0)))
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var actions: some View {
        if usage.canQuit {
            Menu("Encerrar") {
                Button("Reabrir…") { onAction(false, true) }
                Button("Forçar encerramento…") { onAction(true, false) }
                if let url = usage.bundleURL {
                    Divider()
                    Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            } primaryAction: {
                onAction(false, false)
            }
            .controlSize(.small)
            .fixedSize()
        } else {
            Text("segundo plano")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct AppIcon: View {
    let usage: AppUsage
    let size: CGFloat

    var body: some View {
        if let icon = usage.icon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "gearshape.2")
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }
}

enum PercentFormat {
    static func text(_ ratio: Double?) -> String {
        guard let ratio else { return "—" }
        return "\(Int((ratio * 100).rounded()))%"
    }
}

enum DurationFormat {
    static func short(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        if minutes < 60 {
            return String(localized: "\(minutes) min")
        }
        let hours = minutes / 60
        return hours < 24 ? String(localized: "\(hours) h") : String(localized: "\(hours / 24) d")
    }
}

final class MonitorWindowController: NSObject, NSWindowDelegate {
    let model = MonitorModel()
    var onVisibilityChange: ((Bool) -> Void)?

    private let selection = MonitorSelection()
    private let report = SystemReportModel()
    private var window: NSWindow?

    func show(tab: MonitorTab) {
        selection.tab = tab
        let window = self.window ?? makeWindow()
        self.window = window
        onVisibilityChange?(true)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        model.reliefStatus = .idle
        model.usages = []
        model.idleApps = []
        onVisibilityChange?(false)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window else { return }
        onVisibilityChange?(window.occlusionState.contains(.visible))
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: MonitorView(selection: selection, model: model, report: report)))
        window.title = String(localized: "Monitor do Mac")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 860, height: 760))
        window.center()
        window.setFrameAutosaveName("ToolbeltMonitor")
        return window
    }
}
