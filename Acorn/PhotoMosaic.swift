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

/// Arranges the projects overview into rows of cards that always fill the width.
///
/// Each row is a grid of equal column units: a card spans one or more columns and
/// every cover in a row has the same height, so different spans give wide, tall,
/// or square covers.
///
/// | Projects | Layout                                                          |
/// |----------|-----------------------------------------------------------------|
/// | 1        | one full-width square                                           |
/// | 2        | two squares side by side                                        |
/// | 3+       | repeating rows: wide + tall, three squares, tall + wide         |
enum OverviewMosaic {
    struct Card: Identifiable {
        let project: Project
        /// How many column units this card spans.
        let span: Int
        var id: Project.ID { project.id }
    }

    struct Row: Identifiable {
        let cards: [Card]
        /// Cover height, in column units.
        let heightUnits: CGFloat
        var id: Project.ID? { cards.first?.id }

        private var columns: Int { cards.reduce(0) { $0 + $1.span } }

        /// The width of one column unit for the given total width.
        private func unit(in width: CGFloat, spacing: CGFloat) -> CGFloat {
            max((width - spacing * CGFloat(columns - 1)) / CGFloat(columns), 0)
        }

        /// A card's width, including the gaps between the columns it spans.
        func width(of card: Card, in width: CGFloat, spacing: CGFloat) -> CGFloat {
            CGFloat(card.span) * unit(in: width, spacing: spacing) + CGFloat(card.span - 1) * spacing
        }

        /// The shared height of every cover in this row.
        func coverHeight(in width: CGFloat, spacing: CGFloat) -> CGFloat {
            heightUnits * unit(in: width, spacing: spacing)
        }
    }

    /// Row patterns used for three or more projects, repeated in order:
    /// the spans of the cards and the cover height in column units.
    private static let patterns: [(spans: [Int], heightUnits: CGFloat)] = [
        ([2, 1], 1.5),    // a wide card beside a tall one
        ([1, 1, 1], 1),   // three squares
        ([1, 2], 1.5),    // a tall card beside a wide one
    ]

    /// The shape of each row for `count` projects: how many columns each card spans
    /// and the cover height in column units. Shared with the tutorial's miniature overview.
    static func rowShapes(for count: Int) -> [(spans: [Int], heightUnits: CGFloat)] {
        switch count {
        case ...0:
            return []
        case 1, 2:
            return [(Array(repeating: 1, count: count), 1)]
        default:
            var shapes: [(spans: [Int], heightUnits: CGFloat)] = []
            var remaining = count
            var patternIndex = 0
            while remaining > 0 {
                let pattern = patterns[patternIndex % patterns.count]
                if remaining >= pattern.spans.count {
                    shapes.append(pattern)
                    remaining -= pattern.spans.count
                    patternIndex += 1
                } else {
                    // Too few projects left for the next pattern: share the row equally.
                    // A lone last project gets a wide cover rather than a huge square.
                    shapes.append((Array(repeating: 1, count: remaining), remaining == 1 ? 0.6 : 1))
                    remaining = 0
                }
            }
            return shapes
        }
    }

    static func rows(for projects: [Project]) -> [Row] {
        var remaining = projects[...]
        return rowShapes(for: projects.count).map { shape in
            let cards = zip(remaining.prefix(shape.spans.count), shape.spans).map { Card(project: $0, span: $1) }
            remaining = remaining.dropFirst(shape.spans.count)
            return Row(cards: cards, heightUnits: shape.heightUnits)
        }
    }
}
