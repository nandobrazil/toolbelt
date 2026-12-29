import Foundation

struct SwitcherGrid: Equatable {
    static let spacing: CGFloat = 8
    static let padding: CGFloat = 14

    private static let screenShare: CGFloat = 0.9
    private static let iconTileWidth: CGFloat = 132
    private static let iconTileTextHeight: CGFloat = 52
    private static let thumbnailTileWidth: CGFloat = 220
    private static let thumbnailTileTextHeight: CGFloat = 48
    private static let thumbnailScales: [CGFloat] = [1, 0.85, 0.7]
    private static let compactIconSizes: [CGFloat] = [48, 32]
    private static let compactTileWidth: CGFloat = 104

    static let thumbnailHeight: CGFloat = 130

    let columns: Int
    let rows: Int
    let tileSize: CGSize
    let iconSize: CGFloat
    let thumbnailHeight: CGFloat?

    var contentSize: CGSize {
        CGSize(
            width: CGFloat(columns) * tileSize.width + CGFloat(columns - 1) * Self.spacing,
            height: CGFloat(rows) * tileSize.height + CGFloat(rows - 1) * Self.spacing
        )
    }

    static func fitting(count: Int, in available: CGSize, iconSize: CGFloat, showsThumbnails: Bool) -> SwitcherGrid {
        let limit = CGSize(
            width: available.width * screenShare - padding * 2,
            height: available.height * screenShare - padding * 2
        )
        let candidates = tileCandidates(iconSize: iconSize, showsThumbnails: showsThumbnails)
        let grids = candidates.map { arrange(count: count, limit: limit, tile: $0) }
        return grids.first { $0.contentSize.height <= limit.height } ?? grids[grids.count - 1]
    }

    private struct Tile {
        let size: CGSize
        let iconSize: CGFloat
        let thumbnailHeight: CGFloat?
    }

    private static func tileCandidates(iconSize: CGFloat, showsThumbnails: Bool) -> [Tile] {
        var tiles: [Tile] = []
        if showsThumbnails {
            tiles += thumbnailScales.map { scale in
                let height = (thumbnailHeight * scale).rounded()
                return Tile(
                    size: CGSize(width: (thumbnailTileWidth * scale).rounded(), height: height + thumbnailTileTextHeight),
                    iconSize: iconSize,
                    thumbnailHeight: height
                )
            }
        }
        tiles.append(Tile(size: CGSize(width: iconTileWidth, height: iconSize + iconTileTextHeight), iconSize: iconSize, thumbnailHeight: nil))
        tiles += compactIconSizes.filter { $0 < iconSize }.map {
            Tile(size: CGSize(width: compactTileWidth, height: $0 + iconTileTextHeight), iconSize: $0, thumbnailHeight: nil)
        }
        return tiles
    }

    private static func arrange(count: Int, limit: CGSize, tile: Tile) -> SwitcherGrid {
        let maximumColumns = max(1, Int((limit.width + spacing) / (tile.size.width + spacing)))
        let columns = max(1, min(count, maximumColumns))
        let rows = max(1, Int(ceil(Double(count) / Double(columns))))
        return SwitcherGrid(columns: columns, rows: rows, tileSize: tile.size, iconSize: tile.iconSize, thumbnailHeight: tile.thumbnailHeight)
    }
}
