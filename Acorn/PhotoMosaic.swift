import SwiftUI

/// Arranges an unfinished week of photos (1–6, newest first) as a mosaic of different sizes
/// that fills the row. It's built on a 4-column grid of square units, so no tile is ever
/// wider than two columns: half the width.
///
/// | Photos | Layout                                       |
/// |--------|----------------------------------------------|
/// | 1      | one large square                             |
/// | 2      | two large squares                            |
/// | 3      | large square + two wide tiles stacked        |
/// | 4      | large square + two small squares + wide tile |
/// | 5      | large square + four small squares            |
/// | 6      | two large squares + a row of four small ones |
struct MosaicLayout: Layout {
    /// A tile's position and size, in grid units.
    struct Tile {
        let column: Int
        let row: Int
        let width: Int
        let height: Int

        /// Tiles at least two columns wide are shown big enough to need a sharper image.
        var isLarge: Bool { width >= 2 && height >= 2 }
    }

    static let columns = 4
    let tiles: [Tile]
    var spacing: CGFloat = 2

    init(photoCount: Int, spacing: CGFloat = 2) {
        tiles = Self.tiles(for: photoCount)
        self.spacing = spacing
    }

    /// The tiles for `count` photos, newest (and largest) first.
    static func tiles(for count: Int) -> [Tile] {
        let large = { (column: Int, row: Int) in Tile(column: column, row: row, width: 2, height: 2) }
        let small = { (column: Int, row: Int) in Tile(column: column, row: row, width: 1, height: 1) }
        let wide = { (column: Int, row: Int) in Tile(column: column, row: row, width: 2, height: 1) }

        switch count {
        case ...0: return []
        case 1: return [large(0, 0)]
        case 2: return [large(0, 0), large(2, 0)]
        case 3: return [large(0, 0), wide(2, 0), wide(2, 1)]
        case 4: return [large(0, 0), small(2, 0), small(3, 0), wide(2, 1)]
        case 5: return [large(0, 0), small(2, 0), small(3, 0), small(2, 1), small(3, 1)]
        default: return [large(0, 0), large(2, 0), small(0, 2), small(1, 2), small(2, 2), small(3, 2)]
        }
    }

    private var rowCount: Int {
        tiles.map { $0.row + $0.height }.max() ?? 0
    }

    /// The side of one square grid unit for a given total width.
    private func unit(for width: CGFloat) -> CGFloat {
        (width - spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
    }

    private func length(_ units: Int, unit: CGFloat) -> CGFloat {
        CGFloat(units) * unit + CGFloat(max(units - 1, 0)) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: length(rowCount, unit: unit(for: width)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let unit = unit(for: bounds.width)
        for (subview, tile) in zip(subviews, tiles) {
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(tile.column) * (unit + spacing),
                    y: bounds.minY + CGFloat(tile.row) * (unit + spacing)
                ),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: length(tile.width, unit: unit), height: length(tile.height, unit: unit))
            )
        }
    }
}

#Preview {
    let colors: [Color] = [.red, .orange, .yellow, .green, .blue, .purple]
    ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(1...6, id: \.self) { count in
                Text("\(count) photo\(count == 1 ? "" : "s")").font(.caption)
                MosaicLayout(photoCount: count) {
                    ForEach(0..<count, id: \.self) { index in
                        colors[index].clipShape(.rect(cornerRadius: 6))
                    }
                }
            }
        }
        .padding()
    }
}
