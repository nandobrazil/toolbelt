import AppKit

struct ClipboardArchiveEntry {
    struct Image {
        let fileName: String
        let data: Data
    }

    let folder: URL
    let day: String
    let text: String
    let image: Image?
}

final class ClipboardArchive {
    private static let maximumPendingEntries = 200

    private let retryDelay: TimeInterval
    private let queue = DispatchQueue(label: "dev.oconde.toolbelt.clipboard-archive", qos: .utility)
    private var pending: [ClipboardArchiveEntry] = []
    private var isRetryScheduled = false

    private let dayFormatter = ClipboardArchive.formatter("yyyy-MM-dd")
    private let timeFormatter = ClipboardArchive.formatter("HH:mm:ss")
    private let imageNameFormatter = ClipboardArchive.formatter("yyyy-MM-dd_HH-mm-ss")

    private var settings: ClipboardSettings { AppSettings.shared.values.clipboard }

    init(retryDelay: TimeInterval = 60) {
        self.retryDelay = retryDelay
    }

    func appendText(_ text: String, sourceApplication: String?) {
        guard settings.isArchiveEnabled else { return }
        let now = Date()
        let fence = Self.fence(for: text)
        enqueue(ClipboardArchiveEntry(
            folder: folder,
            day: dayFormatter.string(from: now),
            text: "\(header(sourceApplication, at: now))\n\n\(fence)\n\(text)\n\(fence)\n\n",
            image: nil
        ))
    }

    func appendImage(pngData: Data, sourceApplication: String?) {
        guard settings.isArchiveEnabled, settings.archiveIncludesImages else { return }
        let now = Date()
        let fileName = "\(imageNameFormatter.string(from: now))-\(UUID().uuidString.prefix(4)).png"
        enqueue(ClipboardArchiveEntry(
            folder: folder,
            day: dayFormatter.string(from: now),
            text: "\(header(sourceApplication, at: now))\n\n![imagem](images/\(fileName))\n\n",
            image: ClipboardArchiveEntry.Image(fileName: fileName, data: pngData)
        ))
    }

    func enqueue(_ entry: ClipboardArchiveEntry) {
        queue.async { [self] in
            pending.append(entry)
            if pending.count > Self.maximumPendingEntries {
                NSLog("Toolbelt: clipboard archive is unreachable, dropping the oldest pending entry")
                pending.removeFirst()
            }
            writePending()
        }
    }

    func waitForPendingWrites() {
        queue.sync {}
    }

    private var folder: URL {
        URL(fileURLWithPath: settings.archiveFolderPath, isDirectory: true)
    }

    private func writePending() {
        while let entry = pending.first {
            do {
                try Self.write(entry)
            } catch {
                NSLog("Toolbelt: clipboard archive failed, \(pending.count) waiting: \(error.localizedDescription)")
                scheduleRetry()
                return
            }
            pending.removeFirst()
        }
    }

    private func scheduleRetry() {
        guard !isRetryScheduled else { return }
        isRetryScheduled = true
        queue.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
            self?.isRetryScheduled = false
            self?.writePending()
        }
    }

    private func header(_ sourceApplication: String?, at date: Date) -> String {
        let time = timeFormatter.string(from: date)
        guard let sourceApplication, !sourceApplication.isEmpty else { return "## \(time)" }
        return "## \(time) · \(sourceApplication)"
    }

    private static func write(_ entry: ClipboardArchiveEntry) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: entry.folder, withIntermediateDirectories: true)
        if let image = entry.image {
            let imagesFolder = entry.folder.appendingPathComponent("images", isDirectory: true)
            try fileManager.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
            let imageURL = imagesFolder.appendingPathComponent(image.fileName)
            try image.data.write(to: imageURL, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: imageURL.path)
        }
        let fileURL = entry.folder.appendingPathComponent("\(entry.day).md")
        if !fileManager.fileExists(atPath: fileURL.path) {
            try Data("# Área de transferência — \(entry.day)\n\n".utf8).write(to: fileURL)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        }
        let handle = try FileHandle(forWritingTo: fileURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(entry.text.utf8))
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    private static func fence(for text: String) -> String {
        var longestRun = 0
        var currentRun = 0
        for character in text {
            currentRun = character == "`" ? currentRun + 1 : 0
            longestRun = max(longestRun, currentRun)
        }
        return String(repeating: "`", count: max(3, longestRun + 1))
    }
}
