import AppKit
import SwiftUI

enum ChartPalette {
    static let primary = dynamic(light: "#257DE0", dark: "#338CED")
    static let secondary = dynamic(light: "#F47230", dark: "#E76624")
    static let tertiary = dynamic(light: "#00B894", dark: "#00A888")
    static let context = dynamic(light: "#B4B4B8", dark: "#6E6E73")
    static let track = overlay(opacity: 0.1)
    static let grid = overlay(opacity: 0.1)
    static let good = dynamic(light: "#0A8A1C", dark: "#0AAC23")
    static let warning = dynamic(light: "#C77F00", dark: "#FBB315")
    static let critical = NSColor(hex: "#DC3C3D")

    static func severity(pressureLevel: Int) -> NSColor {
        switch pressureLevel {
        case 4...: return critical
        case 2...: return warning
        default: return good
        }
    }

    private static func dynamic(light: String, dark: String) -> NSColor {
        NSColor(name: nil) { NSColor(hex: isDark($0) ? dark : light) }
    }

    private static func overlay(opacity: CGFloat) -> NSColor {
        NSColor(name: nil) { NSColor(white: isDark($0) ? 1 : 0, alpha: opacity) }
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

struct TimeSeriesChart: View {
    let points: [MetricsPoint]
    let start: Date
    let end: Date
    let color: NSColor
    let summary: String
    let value: (MetricsPoint) -> Double
    let detail: (MetricsPoint) -> String

    @State private var hovered: MetricsPoint?

    private static let gridRatios = [0.0, 0.5, 1.0]
    private static let axisWidth: CGFloat = 34
    private static let tooltipWidth: CGFloat = 150
    private static let markerSize: CGFloat = 8

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                plot
                axisLabels
            }
            timeLabels
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private var plot: some View {
        GeometryReader { proxy in
            let geometry = SeriesGeometry(start: start, end: end, size: proxy.size)
            let segments = geometry.segments(points, value: value)
            ZStack(alignment: .topLeading) {
                gridLines(in: geometry)
                areaPath(segments, height: proxy.size.height)
                    .fill(Color(nsColor: color).opacity(0.14))
                linePath(segments)
                    .stroke(Color(nsColor: color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let point = hovered ?? points.last {
                    marker(at: CGPoint(x: geometry.x(of: point.date), y: geometry.y(of: value(point))))
                }
                if let hovered {
                    tooltip(for: hovered, in: geometry)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): hovered = geometry.nearest(to: location.x, in: points)
                case .ended: hovered = nil
                }
            }
        }
    }

    private func gridLines(in geometry: SeriesGeometry) -> some View {
        Path { path in
            for ratio in Self.gridRatios {
                path.move(to: CGPoint(x: 0, y: geometry.y(of: ratio)))
                path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.y(of: ratio)))
            }
        }
        .stroke(Color(nsColor: ChartPalette.grid), lineWidth: 1)
    }

    private func linePath(_ segments: [[CGPoint]]) -> Path {
        Path { path in
            segments.forEach { path.addLines($0) }
        }
    }

    private func areaPath(_ segments: [[CGPoint]], height: CGFloat) -> Path {
        Path { path in
            for segment in segments {
                guard let first = segment.first, let last = segment.last, segment.count > 1 else { continue }
                path.addLines([CGPoint(x: first.x, y: height)] + segment + [CGPoint(x: last.x, y: height)])
                path.closeSubpath()
            }
        }
    }

    private func marker(at position: CGPoint) -> some View {
        Circle()
            .fill(Color(nsColor: color))
            .frame(width: Self.markerSize, height: Self.markerSize)
            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2).padding(-1))
            .position(position)
    }

    private func tooltip(for point: MetricsPoint, in geometry: SeriesGeometry) -> some View {
        let x = geometry.x(of: point.date)
        let isOnRightHalf = x > geometry.size.width / 2
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.secondary.opacity(0.5))
                .frame(width: 1, height: geometry.size.height)
                .offset(x: x)
            VStack(alignment: .leading, spacing: 1) {
                Text(detail(point))
                    .font(.callout.weight(.semibold))
                Text(point.date, format: .dateTime.hour().minute().second())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .windowBackgroundColor)).shadow(color: .black.opacity(0.25), radius: 5, y: 1))
            .frame(width: Self.tooltipWidth, alignment: isOnRightHalf ? .trailing : .leading)
            .offset(x: isOnRightHalf ? x - Self.tooltipWidth - 8 : x + 8, y: 4)
        }
        .allowsHitTesting(false)
    }

    private var axisLabels: some View {
        GeometryReader { proxy in
            ForEach(Self.gridRatios, id: \.self) { ratio in
                Text(verbatim: PercentFormat.text(ratio))
                    .frame(width: Self.axisWidth, alignment: .leading)
                    .position(x: Self.axisWidth / 2, y: proxy.size.height * (1 - ratio))
            }
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(.secondary)
        .frame(width: Self.axisWidth)
    }

    private var timeLabels: some View {
        HStack {
            Text(start, format: .dateTime.hour().minute())
            Spacer()
            Text("Agora")
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(.secondary)
        .padding(.trailing, Self.axisWidth + 6)
    }
}

struct BreakdownPart: Identifiable {
    let title: String
    let bytes: UInt64
    let color: NSColor

    var id: String { title }
}

struct BreakdownBar: View {
    let parts: [BreakdownPart]
    let total: UInt64

    private static let gap: CGFloat = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: Self.gap) {
                    ForEach(parts) { part in
                        Rectangle()
                            .fill(Color(nsColor: part.color))
                            .frame(width: width(of: part, in: proxy.size.width))
                            .help("\(part.title): \(ByteFormat.memory(part.bytes))")
                    }
                    Rectangle().fill(Color(nsColor: ChartPalette.track))
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    ForEach(parts, content: legendItem)
                }
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 4) {
                    ForEach(parts, content: legendItem)
                }
            }
            .font(.caption)
        }
        .accessibilityElement(children: .combine)
    }

    private func legendItem(_ part: BreakdownPart) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(nsColor: part.color))
                .frame(width: 8, height: 8)
            Text(part.title)
                .foregroundStyle(.secondary)
            Text(ByteFormat.memory(part.bytes))
                .monospacedDigit()
        }
        .fixedSize()
    }

    private func width(of part: BreakdownPart, in available: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        let usable = max(available - Self.gap * CGFloat(parts.count), 0)
        return usable * CGFloat(min(Double(part.bytes) / Double(total), 1))
    }
}

struct RatioBar: View {
    let ratio: Double
    let color: NSColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(nsColor: ChartPalette.track))
                Capsule()
                    .fill(Color(nsColor: color))
                    .frame(width: max(proxy.size.width * min(max(ratio, 0), 1), height))
            }
        }
        .frame(height: height)
    }
}

final class SparklineView: NSView {
    private let points: [MetricsPoint]
    private let start: Date
    private let end: Date
    private let color: NSColor
    private let value: (MetricsPoint) -> Double

    init(points: [MetricsPoint], start: Date, end: Date, color: NSColor, value: @escaping (MetricsPoint) -> Double) {
        self.points = points
        self.start = start
        self.end = end
        self.color = color
        self.value = value
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        let inset: CGFloat = 3
        let area = bounds.insetBy(dx: inset, dy: inset)
        let geometry = SeriesGeometry(start: start, end: end, size: area.size)
        ChartPalette.grid.setFill()
        NSRect(x: area.minX, y: area.minY, width: area.width, height: 1).fill()

        let segments = geometry.segments(points, value: value).map { segment in
            segment.map { CGPoint(x: area.minX + $0.x, y: area.maxY - $0.y) }
        }
        for segment in segments where segment.count > 1 {
            let fill = NSBezierPath()
            fill.move(to: CGPoint(x: segment[0].x, y: area.minY))
            segment.forEach(fill.line)
            fill.line(to: CGPoint(x: segment[segment.count - 1].x, y: area.minY))
            fill.close()
            color.withAlphaComponent(0.16).setFill()
            fill.fill()

            let line = NSBezierPath()
            line.lineWidth = 1.5
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            line.move(to: segment[0])
            segment.dropFirst().forEach(line.line)
            color.setStroke()
            line.stroke()
        }
        if let last = segments.last?.last {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)).fill()
        }
    }
}
