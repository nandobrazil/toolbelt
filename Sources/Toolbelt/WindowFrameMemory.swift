import CoreGraphics

struct WindowFrameMemory {
    private struct Entry {
        let original: CGRect
        var applied: CGRect
    }

    private static let maximumWindows = 60
    private static let tolerance: CGFloat = 2

    private var entries: [CGWindowID: Entry] = [:]
    private var order: [CGWindowID] = []

    func original(of window: CGWindowID) -> CGRect? {
        entries[window]?.original
    }

    mutating func record(window: CGWindowID, before: CGRect, after: CGRect) {
        if var entry = entries[window], Self.matches(entry.applied, before) {
            entry.applied = after
            entries[window] = entry
        } else {
            entries[window] = Entry(original: before, applied: after)
        }
        order.removeAll { $0 == window }
        order.append(window)
        while order.count > Self.maximumWindows {
            entries[order.removeFirst()] = nil
        }
    }

    mutating func forget(_ window: CGWindowID) {
        entries[window] = nil
        order.removeAll { $0 == window }
    }

    private static func matches(_ first: CGRect, _ second: CGRect) -> Bool {
        abs(first.minX - second.minX) <= tolerance
            && abs(first.minY - second.minY) <= tolerance
            && abs(first.width - second.width) <= tolerance
            && abs(first.height - second.height) <= tolerance
    }
}
