import AppKit
import SwiftUI

struct MacscanFinding: Decodable, Hashable {
    let level: String
    let text: String
}

struct MacscanRow: Decodable, Hashable {
    let label: String
    let value: String
    let ratio: Double?
    let level: String?
}

struct MacscanSection: Decodable, Hashable {
    let title: String
    let subtitle: String?
    let rows: [MacscanRow]
}

struct MacscanReport: Decodable {
    let generatedAt: String
    let machine: String
    let findings: [MacscanFinding]
    let sections: [MacscanSection]
}

final class SystemReportModel: ObservableObject {
    @Published var report: MacscanReport?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var includesDisk = false
    @Published var isPythonMissing = false

    func load(includingDisk: Bool = false) {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        includesDisk = includingDisk
        isPythonMissing = false
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        CommandLineTool.run(
            "macscan",
            arguments: ["--json"] + (includingDisk ? ["--disk"] : []),
            environment: ["MACSCAN_LANG": language]
        ) { [weak self] result in
            self?.finish(result)
        }
    }

    private func finish(_ result: Result<Data, CommandLineToolError>) {
        isLoading = false
        switch result {
        case .success(let data):
            do {
                report = try JSONDecoder().decode(MacscanReport.self, from: data)
            } catch {
                errorMessage = String(localized: "Não consegui ler o relatório: \(error.localizedDescription)")
            }
        case .failure(.pythonMissing):
            isPythonMissing = true
        case .failure(let error):
            errorMessage = String(localized: "Não consegui rodar o macscan: \(error.localizedDescription)")
        }
    }
}

struct SystemReportView: View {
    @ObservedObject var model: SystemReportModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let errorMessage = model.errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    if model.isPythonMissing {
                        PythonMissingView()
                    }
                    if let report = model.report {
                        FindingsView(findings: report.findings)
                        ForEach(report.sections, id: \.self) { section in
                            SectionCard(section: section)
                        }
                    } else if model.isLoading {
                        ProgressView("Analisando o Mac…")
                            .frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
                .padding(18)
            }
        }
        .onAppear {
            if model.report == nil {
                model.load()
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.report?.machine ?? "macscan")
                    .font(.headline)
                Text(model.isLoading ? "Analisando…" : "Gerado às \(generatedTime)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isLoading {
                ProgressView().controlSize(.small)
            }
            Button("Analisar pastas") {
                model.load(includingDisk: true)
            }
            .help("Inclui as pastas que mais ocupam espaço; leva mais tempo")
            .disabled(model.isLoading)
            Button {
                model.load(includingDisk: model.includesDisk)
            } label: {
                Label("Atualizar relatório", systemImage: "arrow.clockwise")
            }
            .disabled(model.isLoading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var generatedTime: String {
        guard let generatedAt = model.report?.generatedAt else { return "—" }
        let parts = generatedAt.split(separator: "T")
        guard parts.count == 2 else { return generatedAt }
        return String(parts[1].prefix(5))
    }
}

private struct PythonMissingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Falta uma peça da Apple", systemImage: "shippingbox")
                .font(.headline)
            Text("O relatório usa o Python que vem nas Ferramentas de Linha de Comando da Apple. A instalação é gratuita, feita pelo próprio macOS, e leva alguns minutos. Depois, clique em Atualizar relatório.")
                .foregroundStyle(.secondary)
            Button("Instalar as ferramentas da Apple…", action: PythonRuntime.requestInstallation)
                .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }
}

private struct FindingsView: View {
    let findings: [MacscanFinding]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if findings.isEmpty {
                Label("Tudo certo", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            } else {
                Text(findings.count == 1 ? "1 ponto de atenção" : "\(findings.count) pontos de atenção")
                    .font(.headline)
                ForEach(findings, id: \.self) { finding in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(color(for: finding.level))
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                        Text(finding.text)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }

    private func color(for level: String) -> Color {
        switch level {
        case "critical": return .red
        case "warning": return .orange
        default: return .blue
        }
    }
}

private struct SectionCard: View {
    let section: MacscanSection

    private static let labelWidth: CGFloat = 120
    private static let rankedLabelWidth: CGFloat = 280
    private static let rankedValueWidth: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.title)
                    .font(.headline)
                if let subtitle = section.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                if isRanking, let ratio = row.ratio {
                    rankedRow(row, ratio: ratio)
                } else {
                    plainRow(row)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.05)))
    }

    private var isRanking: Bool {
        section.rows.allSatisfy { $0.ratio != nil }
    }

    private func plainRow(_ row: MacscanRow) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(row.label)
                .foregroundStyle(.secondary)
                .frame(width: Self.labelWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(row.value)
                    .textSelection(.enabled)
                if let ratio = row.ratio {
                    RatioBar(ratio: ratio, color: color(for: row.level))
                        .padding(.bottom, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rankedRow(_ row: MacscanRow, ratio: Double) -> some View {
        HStack(spacing: 12) {
            Text(row.label)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(row.label)
                .frame(width: Self.rankedLabelWidth, alignment: .leading)
            RatioBar(ratio: ratio, color: color(for: row.level))
            Text(row.value)
                .monospacedDigit()
                .frame(width: Self.rankedValueWidth, alignment: .trailing)
        }
    }

    private func color(for level: String?) -> NSColor {
        switch level {
        case "critical": return ChartPalette.critical
        case "warning": return ChartPalette.warning
        default: return ChartPalette.primary
        }
    }
}
