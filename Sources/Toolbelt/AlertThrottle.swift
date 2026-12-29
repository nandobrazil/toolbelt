import Foundation

struct AlertThrottle {
    private static let cooldown: TimeInterval = 60 * 60

    private var active: Set<String> = []
    private var lastNotification: [String: Date] = [:]

    mutating func shouldNotify(_ alert: String, isActive: Bool, isCleared: Bool, at now: Date) -> Bool {
        if isCleared {
            active.remove(alert)
            return false
        }
        guard isActive, !active.contains(alert) else { return false }
        if let last = lastNotification[alert], now.timeIntervalSince(last) < Self.cooldown {
            return false
        }
        active.insert(alert)
        lastNotification[alert] = now
        return true
    }
}
