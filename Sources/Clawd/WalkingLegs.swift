import CoreGraphics
import Foundation

/// Makes Clawd's legs walk. Every sprite draws his four legs standing still,
/// so a walking Clawd only slid along. While he walks, each frame is shown
/// in two versions, one with the outer left and inner right feet lifted and
/// one with the other two, swapped every step: a trot. The legs are found in
/// the pixels, frame by frame, the way `ClawdHead` finds the head, so it
/// works for every sprite whose feet show and leaves the rest alone (lying
/// down, legs hidden behind a prop, sprites that walk on their own).
enum WalkingLegs {

    /// Seconds per step, roughly; each sprite rounds it so its loop holds a
    /// whole, even number of steps and the trot loops with it.
    static let stepDuration = 0.25
    /// Widest a run of body pixels can be and still be one leg: legs are one
    /// unit (~7 px) wide.
    static let maximumLegWidth = Int((ClawdHead.unit * 1.6).rounded())
    /// Shortest legs worth animating.
    static let minimumLegRows = Int((ClawdHead.unit * 1.2).rounded())
    /// How far a lifted foot comes off the ground.
    static let liftRows = Int((ClawdHead.unit * 0.8).rounded())

    /// One leg: its columns, inclusive.
    struct Leg: Equatable {
        var minX: Int
        var maxX: Int
    }

    /// Clawd's feet in one frame, rows counted from the top.
    struct Stance: Equatable {
        /// Lowest row with a foot in it.
        var ground: Int
        /// How many rows up from `ground` are legs only.
        var legRows: Int
        /// Left to right.
        var legs: [Leg]

        /// The legs lifted on `phase` 0 or 1: alternate ones, so with four
        /// legs it's the outer left and inner right, then the other two.
        func lifted(phase: Int) -> [Leg] {
            legs.enumerated().filter { $0.offset % 2 == phase % 2 }.map(\.element)
        }
    }

    /// Runs of `isBody` pixels in row `y`, joining runs split by a single
    /// pixel of something else.
    private static func runs(y: Int, width: Int, isBody: (Int, Int) -> Bool) -> [Leg] {
        var result: [Leg] = []
        var x = 0
        while x < width {
            guard isBody(x, y) else { x += 1; continue }
            var end = x
            while end + 1 < width, isBody(end + 1, y) || (end + 2 < width && isBody(end + 2, y)) {
                end += isBody(end + 1, y) ? 1 : 2
            }
            result.append(Leg(minX: x, maxX: end))
            x = end + 1
        }
        return result
    }

    /// Where Clawd stands in a frame: the bottom rows where his body is only
    /// two to four narrow columns. nil when no such legs show.
    static func stance(width: Int, height: Int, isBody: (Int, Int) -> Bool) -> Stance? {
        guard let ground = (0..<height).reversed().first(where: { y in
            (0..<width).contains { isBody($0, y) }
        }) else { return nil }
        let feet = runs(y: ground, width: width, isBody: isBody)
        guard (2...4).contains(feet.count), feet.allSatisfy({ $0.maxX - $0.minX + 1 <= maximumLegWidth }) else {
            return nil
        }
        var rows = 0
        var y = ground
        while y >= 0 {
            let row = runs(y: y, width: width, isBody: isBody)
            guard !row.isEmpty, row.allSatisfy({ $0.maxX - $0.minX + 1 <= maximumLegWidth }) else { break }
            rows += 1
            y -= 1
        }
        guard rows >= minimumLegRows else { return nil }
        return Stance(ground: ground, legRows: rows, legs: feet)
    }

    /// Clears the bottom of each leg lifted on `phase`, so those feet look
    /// raised. Takes body pixels and the half-transparent ones around them
    /// (the anti-aliased edge, a pixel to each side and just below the
    /// ground), never anything opaque of another colour, like a prop on the
    /// floor. RGBA or BGRA, premultiplied, top row first.
    static func lift(_ stance: Stance, phase: Int, pixels: UnsafeMutablePointer<UInt8>,
                     width: Int, height: Int, bytesPerRow: Int, isBody: (Int, Int) -> Bool) {
        let rows = min(liftRows, stance.legRows - 2)
        guard rows > 0 else { return }
        for leg in stance.lifted(phase: phase) {
            for y in (stance.ground - rows + 1)...min(height - 1, stance.ground + 2) {
                for x in max(0, leg.minX - 1)...min(width - 1, leg.maxX + 1) {
                    let alpha = pixels[y * bytesPerRow + x * 4 + 3]
                    guard (y <= stance.ground && isBody(x, y)) || (alpha > 0 && alpha < 230) else { continue }
                    let i = y * bytesPerRow + x * 4
                    pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0; pixels[i + 3] = 0
                }
            }
        }
    }

    /// One stretch of the walking loop: frame `frame` with the feet of
    /// `phase` lifted, for `delay` seconds.
    struct Segment: Equatable {
        var frame: Int
        var phase: Int
        var delay: Double
    }

    /// The sprite's frames cut at every step: a frame that spans a step
    /// boundary shows in both phases. The loop holds an even number of steps
    /// close to `stepDuration`, so it ends on the phase it started with.
    /// Slivers too short to show are folded into the stretch before them.
    static func timeline(delays: [Double], step target: Double = stepDuration) -> [Segment] {
        let total = delays.reduce(0, +)
        guard total > 0, !delays.isEmpty else { return [] }
        var steps = max(2, Int((total / target).rounded()))
        if steps % 2 == 1 { steps += 1 }
        let step = total / Double(steps)
        var segments: [Segment] = []
        var start = 0.0
        for (frame, delay) in delays.enumerated() {
            let end = start + delay
            var t = start
            while t < end - 1e-9 {
                let index = Int((t + 1e-9) / step)
                let boundary = Double(index + 1) * step
                let stop = min(end, boundary)
                let piece = Segment(frame: frame, phase: index % 2, delay: stop - t)
                if let last = segments.last, last.frame == piece.frame, last.phase == piece.phase {
                    segments[segments.count - 1].delay += piece.delay
                } else if piece.delay < 0.02, !segments.isEmpty {
                    segments[segments.count - 1].delay += piece.delay
                } else {
                    segments.append(piece)
                }
                t = stop
            }
            start = end
        }
        return segments
    }
}
