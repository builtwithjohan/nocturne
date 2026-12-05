import Foundation

/// A star in a constellation, in normalized coordinates (0...1, y pointing down
/// to match screen space).
public struct StarPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// An edge between two stars (indices into `stars`).
public struct StarEdge: Sendable, Equatable {
    public let a: Int
    public let b: Int
    public init(_ a: Int, _ b: Int) { self.a = a; self.b = b }
}

/// A real constellation: its stars (in canonical reading order) and the lines
/// that connect them.
public struct Constellation: Sendable, Equatable {
    public let name: String
    public let stars: [StarPoint]
    public let edges: [StarEdge]
    public init(_ name: String, _ stars: [StarPoint], _ edges: [StarEdge]) {
        self.name = name; self.stars = stars; self.edges = edges
    }
}

/// A catalog of recognizable constellations, used to lay out a line's words on
/// an actual star pattern. A line with N words uses a constellation that has
/// exactly N stars; lines outside the covered range fall back to a free scatter.
public enum ConstellationCatalog {

    /// Pick a constellation with exactly `wordCount` stars, varied by `seed`.
    public static func pick(wordCount: Int, seed: Int) -> Constellation? {
        let options = all.filter { $0.stars.count == wordCount }
        guard !options.isEmpty else { return nil }
        return options[abs(seed) % options.count]
    }

    public static let all: [Constellation] = [
        Constellation("Summer Triangle",
            [StarPoint(0.20, 0.18), StarPoint(0.85, 0.30), StarPoint(0.50, 0.85)],
            [StarEdge(0, 1), StarEdge(1, 2), StarEdge(2, 0)]),

        Constellation("Crux",
            [StarPoint(0.50, 0.06), StarPoint(0.50, 0.94), StarPoint(0.10, 0.52), StarPoint(0.90, 0.48)],
            [StarEdge(0, 1), StarEdge(2, 3)]),

        Constellation("Cassiopeia",
            [StarPoint(0.04, 0.38), StarPoint(0.27, 0.74), StarPoint(0.50, 0.30),
             StarPoint(0.74, 0.72), StarPoint(0.96, 0.36)],
            [StarEdge(0, 1), StarEdge(1, 2), StarEdge(2, 3), StarEdge(3, 4)]),

        Constellation("Cygnus",
            [StarPoint(0.50, 0.06), StarPoint(0.50, 0.52), StarPoint(0.92, 0.58),
             StarPoint(0.08, 0.54), StarPoint(0.50, 0.94)],
            [StarEdge(0, 1), StarEdge(1, 4), StarEdge(1, 2), StarEdge(1, 3)]),

        Constellation("Lyra",
            [StarPoint(0.50, 0.08), StarPoint(0.33, 0.44), StarPoint(0.67, 0.46),
             StarPoint(0.30, 0.78), StarPoint(0.70, 0.80), StarPoint(0.50, 0.62)],
            [StarEdge(0, 1), StarEdge(0, 2), StarEdge(1, 3), StarEdge(2, 4),
             StarEdge(3, 5), StarEdge(4, 5)]),

        Constellation("Orion",
            [StarPoint(0.72, 0.12), StarPoint(0.28, 0.16), StarPoint(0.60, 0.50),
             StarPoint(0.50, 0.52), StarPoint(0.40, 0.54), StarPoint(0.68, 0.90),
             StarPoint(0.32, 0.88)],
            [StarEdge(1, 0), StarEdge(0, 2), StarEdge(1, 4), StarEdge(2, 3),
             StarEdge(3, 4), StarEdge(2, 5), StarEdge(4, 6)]),

        Constellation("Big Dipper",
            [StarPoint(0.06, 0.30), StarPoint(0.09, 0.58), StarPoint(0.33, 0.64),
             StarPoint(0.37, 0.40), StarPoint(0.58, 0.36), StarPoint(0.80, 0.30),
             StarPoint(0.97, 0.22)],
            [StarEdge(0, 1), StarEdge(1, 2), StarEdge(2, 3), StarEdge(3, 0),
             StarEdge(3, 4), StarEdge(4, 5), StarEdge(5, 6)]),

        Constellation("Scorpius",
            [StarPoint(0.12, 0.18), StarPoint(0.20, 0.34), StarPoint(0.30, 0.50),
             StarPoint(0.43, 0.60), StarPoint(0.56, 0.63), StarPoint(0.69, 0.58),
             StarPoint(0.80, 0.69), StarPoint(0.85, 0.84)],
            [StarEdge(0, 1), StarEdge(1, 2), StarEdge(2, 3), StarEdge(3, 4),
             StarEdge(4, 5), StarEdge(5, 6), StarEdge(6, 7)]),
    ]
}
