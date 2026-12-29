import AppKit
import CryptoKit
import ImageIO

struct ClipboardEntry: Codable, Equatable {
    enum Kind: String, Codable {
        case text
        case image
    }

    let id: UUID
    let kind: Kind
    let text: String?
    let imageFileName: String?
    let imageHash: String?
    let sourceApplication: String?
    let createdAt: Date
    var isPinned = false

    init(
        id: UUID = UUID(),
        kind: Kind,
        text: String? = nil,
        imageFileName: String? = nil,
        imageHash: String? = nil,
        sourceApplication: String? = nil,
        createdAt: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.imageFileName = imageFileName
        self.imageHash = imageHash
        self.sourceApplication = sourceApplication
        self.createdAt = createdAt
        self.isPinned = isPinned
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decode(Kind.self, forKey: .kind)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        imageFileName = try container.decodeIfPresent(String.self, forKey: .imageFileName)
        imageHash = try container.decodeIfPresent(String.self, forKey: .imageHash)
        sourceApplication = try? container.decodeIfPresent(String.self, forKey: .sourceApplication)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        isPinned = (try? container.decodeIfPresent(Bool.self, forKey: .isPinned)) ?? false
    }

    static func text(_ value: String) -> ClipboardEntry {
        ClipboardEntry(kind: .text, text: value)
    }

    func matches(_ query: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if sourceApplication?.range(of: query, options: options) != nil {
            return true
        }
        switch kind {
        case .text: return text?.range(of: query, options: options) != nil
        case .image: return Self.imageKeywords.range(of: query, options: options) != nil
        }
    }

    private static let imageKeywords = "imagem image print screenshot"
}

struct StoredClipboardImage {
    let fileName: String
    let hash: String
}

final class ClipboardStore {
    static let maximumTextBytes = 1_000_000

    private let directory: URL
    private let limits: () -> (items: Int, images: Int)
    private let persistenceQueue = DispatchQueue(label: "dev.oconde.toolbelt.clipboard-store", qos: .utility)
    private let imagesDirectory: URL
    private let indexURL: URL
    private var thumbnails: [UUID: NSImage] = [:]
    private(set) var entries: [ClipboardEntry] = []

    init(directory: URL = AppPaths.support, limits: @escaping () -> (items: Int, images: Int) = ClipboardStore.configuredLimits) {
        self.directory = directory
        self.limits = limits
        imagesDirectory = directory.appendingPathComponent("clipboard-images", isDirectory: true)
        indexURL = directory.appendingPathComponent("clipboard-history-v2.json")
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    static func configuredLimits() -> (items: Int, images: Int) {
        let settings = AppSettings.shared.values.clipboard
        return (settings.historyLimit, settings.imageLimit)
    }

    var displayEntries: [ClipboardEntry] {
        entries.filter(\.isPinned) + entries.filter { !$0.isPinned }
    }

    func load() {
        if let data = try? Data(contentsOf: indexURL),
           let stored = try? JSONDecoder().decode([ClipboardEntry].self, from: data) {
            entries = stored.filter { $0.kind == .text || imageURL(for: $0).map(fileExists) == true }
        } else {
            migrateLegacyTextHistory()
        }
    }

    func addText(_ text: String, sourceApplication: String? = nil) {
        guard text.utf8.count <= Self.maximumTextBytes else {
            NSLog("Toolbelt: copied text is too large for the history (\(text.utf8.count) bytes)")
            return
        }
        if let index = entries.firstIndex(where: { $0.kind == .text && $0.text == text }) {
            moveToFront(index)
            return
        }
        insert(ClipboardEntry(kind: .text, text: text, sourceApplication: sourceApplication))
    }

    func addImage(pngData: Data, sourceApplication: String? = nil) {
        guard let image = writeImage(pngData: pngData) else { return }
        addImage(image, sourceApplication: sourceApplication)
    }

    func addImage(_ image: StoredClipboardImage, sourceApplication: String? = nil) {
        if let index = entries.firstIndex(where: { $0.imageHash == image.hash }) {
            moveToFront(index)
            return
        }
        insert(ClipboardEntry(kind: .image, imageFileName: image.fileName, imageHash: image.hash, sourceApplication: sourceApplication))
    }

    func writeImage(pngData: Data) -> StoredClipboardImage? {
        let hash = SHA256.hash(data: pngData).map { String(format: "%02x", $0) }.joined()
        let fileName = "\(hash.prefix(24)).png"
        let fileURL = imagesDirectory.appendingPathComponent(fileName)
        do {
            try pngData.write(to: fileURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            NSLog("Toolbelt: failed to store clipboard image: \(error)")
            return nil
        }
        return StoredClipboardImage(fileName: fileName, hash: hash)
    }

    func promote(_ entry: ClipboardEntry) {
        guard let index = index(of: entry) else { return }
        moveToFront(index)
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let index = index(of: entry) else { return }
        entries[index].isPinned.toggle()
        applyLimits()
        save()
    }

    func remove(_ entry: ClipboardEntry) {
        guard let index = index(of: entry) else { return }
        discard(entries.remove(at: index))
        save()
    }

    func clear() {
        entries.filter { !$0.isPinned }.forEach(discard)
        entries.removeAll { !$0.isPinned }
        save()
    }

    func imageURL(for entry: ClipboardEntry) -> URL? {
        entry.imageFileName.map { imagesDirectory.appendingPathComponent($0) }
    }

    func thumbnail(for entry: ClipboardEntry, maximumPixelSize: Int) -> NSImage? {
        if let cached = thumbnails[entry.id] {
            return cached
        }
        guard let url = imageURL(for: entry), let image = Self.downsampledImage(at: url, maximumPixelSize: maximumPixelSize) else { return nil }
        thumbnails[entry.id] = image
        return image
    }

    func releaseThumbnails() {
        thumbnails.removeAll()
    }

    func applyLimits() {
        let limits = limits()
        let unpinned = entries.filter { !$0.isPinned }
        let overflowingItems = unpinned.dropFirst(max(limits.items, 1))
        let overflowingImages = unpinned.filter { $0.kind == .image }.dropFirst(max(limits.images, 0))
        let removedIdentifiers = Set((overflowingItems + overflowingImages).map(\.id))
        guard !removedIdentifiers.isEmpty else { return }
        entries.filter { removedIdentifiers.contains($0.id) }.forEach(discard)
        entries.removeAll { removedIdentifiers.contains($0.id) }
        save()
    }

    func waitForPendingWrites() {
        persistenceQueue.sync {}
    }

    var imageBytes: Int {
        entries.compactMap(imageURL).reduce(0) { total, url in
            total + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    private static func downsampledImage(at url: URL, maximumPixelSize: Int) -> NSImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize
        ] as [CFString: Any] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    private func index(of entry: ClipboardEntry) -> Int? {
        entries.firstIndex { $0.id == entry.id }
    }

    private func moveToFront(_ index: Int) {
        entries.insert(entries.remove(at: index), at: 0)
        save()
    }

    private func insert(_ entry: ClipboardEntry) {
        entries.insert(entry, at: 0)
        applyLimits()
        save()
    }

    private func discard(_ entry: ClipboardEntry) {
        thumbnails[entry.id] = nil
        guard let url = imageURL(for: entry) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    private func migrateLegacyTextHistory() {
        let legacyURL = directory.appendingPathComponent("clipboard-history.json")
        guard let data = try? Data(contentsOf: legacyURL),
              let texts = try? JSONDecoder().decode([String].self, from: data) else { return }
        entries = texts.prefix(limits().items).map(ClipboardEntry.text)
        save()
        try? FileManager.default.removeItem(at: legacyURL)
    }

    private func save() {
        let snapshot = entries
        let indexURL = indexURL
        persistenceQueue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            do {
                try data.write(to: indexURL, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: indexURL.path)
            } catch {
                NSLog("Toolbelt: failed to save clipboard history: \(error)")
            }
        }
    }
}
