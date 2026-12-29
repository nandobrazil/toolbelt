import AppKit
import XCTest
@testable import Toolbelt

final class ClipboardStoreTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/")
    private var stores: [ClipboardStore] = []

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("toolbelt-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        stores.forEach { $0.waitForPendingWrites() }
        stores.removeAll()
        try FileManager.default.removeItem(at: directory)
    }

    func testRepeatedTextMovesToTheFrontInsteadOfDuplicating() {
        let store = makeStore()
        ["one", "two", "one"].forEach { store.addText($0) }

        XCTAssertEqual(store.entries.compactMap(\.text), ["one", "two"])
    }

    func testPinnedEntriesSurviveTheLimitAndTheClear() {
        let store = makeStore(items: 2)
        store.addText("pinned")
        store.togglePin(store.entries[0])
        ["a", "b", "c"].forEach { store.addText($0) }

        XCTAssertEqual(store.displayEntries.compactMap(\.text), ["pinned", "c", "b"])

        store.clear()

        XCTAssertEqual(store.entries.compactMap(\.text), ["pinned"])
    }

    func testHistoryIsRestoredFromDisk() {
        let store = makeStore()
        store.addText("kept", sourceApplication: "Notes")
        store.togglePin(store.entries[0])
        store.waitForPendingWrites()

        let restored = makeStore()
        restored.load()

        XCTAssertEqual(restored.entries, store.entries)
        XCTAssertEqual(restored.entries.first?.sourceApplication, "Notes")
        XCTAssertTrue(restored.entries.first?.isPinned == true)
    }

    func testEntriesSavedByOlderVersionsStillLoad() throws {
        let legacy = """
        [{"id":"6F1C1B0E-8C1B-4B5A-9C38-1D0C6A2F3B4C","kind":"text","text":"old","createdAt":790000000}]
        """
        try Data(legacy.utf8).write(to: directory.appendingPathComponent("clipboard-history-v2.json"))
        let store = makeStore()

        store.load()

        XCTAssertEqual(store.entries.compactMap(\.text), ["old"])
        XCTAssertFalse(store.entries[0].isPinned)
        XCTAssertNil(store.entries[0].sourceApplication)
    }

    func testVeryLargeTextStaysOutOfTheHistory() {
        let store = makeStore()
        store.addText(String(repeating: "x", count: ClipboardStore.maximumTextBytes + 1))

        XCTAssertTrue(store.entries.isEmpty)
    }

    func testRemovingAnImageDeletesItsFile() throws {
        let store = makeStore()
        store.addImage(pngData: try pngData(width: 40, height: 30))
        let url = try XCTUnwrap(store.imageURL(for: store.entries[0]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        store.remove(store.entries[0])

        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testThumbnailsAreDownsampled() throws {
        let store = makeStore()
        store.addImage(pngData: try pngData(width: 2_000, height: 1_000))

        let thumbnail = try XCTUnwrap(store.thumbnail(for: store.entries[0], maximumPixelSize: 200))
        let pixels = try XCTUnwrap(thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil))

        XCTAssertEqual(pixels.width, 200)
        XCTAssertEqual(pixels.height, 100)
    }

    func testSearchIgnoresAccentsAndMatchesTheSourceApplication() {
        let entry = ClipboardEntry(kind: .text, text: "Reunião de quinta", sourceApplication: "Calendário")

        XCTAssertTrue(entry.matches("reuniao"))
        XCTAssertTrue(entry.matches("calendario"))
        XCTAssertFalse(entry.matches("sexta"))
    }

    func testPickerKeepsASingleColumnAfterManyOpenings() {
        let store = makeStore()
        store.addText("one")
        let picker = ClipboardPicker(store: store)
        (1...5).forEach { _ in _ = picker.makeSnapshotContent() }

        XCTAssertEqual(picker.columnCount, 1)
    }

    func testArchiveKeepsEntriesUntilTheFolderIsReachable() throws {
        let blocked = directory.appendingPathComponent("blocked")
        try Data().write(to: blocked)
        let archive = ClipboardArchive(retryDelay: 0.05)
        archive.enqueue(ClipboardArchiveEntry(folder: blocked, day: "2026-12-28", text: "first\n", image: nil))
        archive.waitForPendingWrites()
        XCTAssertFalse(FileManager.default.fileExists(atPath: blocked.appendingPathComponent("2026-12-28.md").path))

        try FileManager.default.removeItem(at: blocked)
        Thread.sleep(forTimeInterval: 0.3)
        archive.waitForPendingWrites()

        let content = try String(contentsOf: blocked.appendingPathComponent("2026-12-28.md"), encoding: .utf8)
        XCTAssertTrue(content.hasSuffix("first\n"))
    }

    private func makeStore(items: Int = 40, images: Int = 20) -> ClipboardStore {
        let store = ClipboardStore(directory: directory) { (items, images) }
        stores.append(store)
        return store
    }

    private func pngData(width: Int, height: Int) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
}
