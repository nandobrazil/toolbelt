import Foundation

struct MetricsPoint: Equatable {
    let date: Date
    let memoryRatio: Double
    let cpuRatio: Double
    let swapUsed: UInt64
    let pressureLevel: Int
}

enum MetricsRange: String, CaseIterable, Identifiable {
    case fiveMinutes
    case oneHour
    case sixHours

    var id: String { rawValue }

    var duration: TimeInterval {
        switch self {
        case .fiveMinutes: return 5 * 60
        case .oneHour: return 60 * 60
        case .sixHours: return MetricsHistory.lifetime
        }
    }

    var title: String {
        switch self {
        case .fiveMinutes: return String(localized: "5 min")
        case .oneHour: return String(localized: "1 hora")
        case .sixHours: return String(localized: "6 horas")
        }
    }
}

struct MetricsHistory {
    static let lifetime: TimeInterval = 6 * 60 * 60
    static let maximumGap: TimeInterval = 4 * 60

    private static let detailedLifetime: TimeInterval = 5 * 60
    private static let coarseSpacing: TimeInterval = 15

    private(set) var points: [MetricsPoint] = []

    mutating func append(_ point: MetricsPoint) {
        points.append(point)
        thinOut(now: point.date)
    }

    func points(in range: MetricsRange, now: Date) -> [MetricsPoint] {
        let start = now.addingTimeInterval(-range.duration)
        return points.filter { $0.date >= start }
    }

    private mutating func thinOut(now: Date) {
        let expiration = now.addingTimeInterval(-Self.lifetime)
        let detailStart = now.addingTimeInterval(-Self.detailedLifetime)
        var lastKept = Date.distantPast
        points.removeAll { point in
            if point.date < expiration {
                return true
            }
            if point.date < detailStart, point.date.timeIntervalSince(lastKept) < Self.coarseSpacing {
                return true
            }
            lastKept = point.date
            return false
        }
    }
}

struct SeriesGeometry {
    let start: Date
    let end: Date
    let size: CGSize

    func x(of date: Date) -> CGFloat {
        let duration = end.timeIntervalSince(start)
        guard duration > 0 else { return 0 }
        return CGFloat(date.timeIntervalSince(start) / duration) * size.width
    }

    func y(of ratio: Double) -> CGFloat {
        size.height * CGFloat(1 - min(max(ratio, 0), 1))
    }

    func segments(_ points: [MetricsPoint], value: (MetricsPoint) -> Double) -> [[CGPoint]] {
        var segments: [[CGPoint]] = []
        var previousDate: Date?
        for point in points {
            let position = CGPoint(x: x(of: point.date), y: y(of: value(point)))
            if let previousDate, point.date.timeIntervalSince(previousDate) <= MetricsHistory.maximumGap {
                segments[segments.count - 1].append(position)
            } else {
                segments.append([position])
            }
            previousDate = point.date
        }
        return segments
    }

    func nearest(to x: CGFloat, in points: [MetricsPoint]) -> MetricsPoint? {
        points.min { abs(self.x(of: $0.date) - x) < abs(self.x(of: $1.date) - x) }
    }
}
