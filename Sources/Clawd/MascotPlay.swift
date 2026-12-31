import AppKit
import QuartzCore

/// Clawds playing: high-fives when two meet, being thrown around the desktop,
/// and the squash-and-stretch that goes with compaction and landings. Rules
/// here are free of views so tests can drive them; `MascotTroupe` applies them.
enum MascotPlay {

    // MARK: - High-fives

    /// States in which a Clawd is free to play. Busy ones (thinking, working,
    /// asking, error) turn back instead, so their state stays readable.
    static let socialStates: Set<ClawdState> = [.idle, .awaiting]

    /// How long a high-five lasts: both stop and jump with the happy sprite.
    static let highFiveDuration: TimeInterval = 1.6
    /// A Clawd who just high-fived won't again for this long, so a crowded
    /// lane doesn't turn into nonstop clapping.
    static let highFiveCooldown: TimeInterval = 30

    /// Clawd's body with arms out, in GIF pixels: two Clawds this far apart
    /// (centre to centre) are touching hands.
    static let reachPixels: CGFloat = 88

    /// One walker on a lane, as far as meeting goes.
    struct Walker {
        var centerX: CGFloat
        var direction: CGFloat
        /// Points from the centre to the fingertips.
        var reach: CGFloat
    }

    /// Whether `a` and `b` are walking into each other and close enough to
    /// touch hands. Order doesn't matter.
    static func meets(_ a: Walker, _ b: Walker) -> Bool {
        let (left, right) = a.centerX <= b.centerX ? (a, b) : (b, a)
        guard left.direction > 0, right.direction < 0 else { return false }
        return right.centerX - left.centerX <= left.reach + right.reach
    }

    // MARK: - Pace

    /// How fast a Clawd walks in each state, times its own speed. Everyone
    /// walks, all the time; what changes is how: pacing slowly while thinking,
    /// hurrying over while asking for you, limping after an error, and
    /// barely shuffling while asleep (he sleepwalks).
    static func pace(for state: ClawdState) -> CGFloat {
        switch state {
        case .sleeping: return 0.35
        case .error: return 0.45
        case .thinking: return 0.6
        case .waking: return 0.8
        case .awaiting: return 0.9
        case .idle, .notification: return 1
        case .working: return 1.1
        case .happy: return 1.3
        case .asking: return 1.5
        }
    }

    // MARK: - Gait

    /// Animation key for the step bounce on a mascot's view layer.
    static let gaitKey = "clawd.gait"
    /// How high each step lifts Clawd, in GIF pixels: one Retina pixel on the
    /// Touch Bar, two on a Medium desktop pet.
    static let stepLiftPixels: CGFloat = 2
    /// Seconds per step at pace 1.
    static let stepDuration: CFTimeInterval = 0.28

    /// States whose sprite already moves Clawd's feet (the sleepwalker
    /// shuffles), so the stage adds no bounce of its own.
    static let ownGaitStates: Set<ClawdState> = [.sleeping]

    /// A little bounce on every step, on top of whatever the layer is doing:
    /// up a pixel or two, then down, snapping like the pixel art it moves.
    /// Faster steps for a faster pace.
    static func gait(lift: CGFloat, pace: CGFloat) -> CAAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.y")
        animation.values = [0, lift]
        animation.keyTimes = [0, 0.5]
        animation.calculationMode = .discrete
        animation.isAdditive = true
        animation.duration = stepDuration * 2 / Double(max(pace, 0.2))
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        return animation
    }

    // MARK: - Tricks

    /// Something a free Clawd does now and then, on top of walking.
    enum Trick: CaseIterable {
        /// A pirouette: he turns all the way round on the spot.
        case spin
        /// A big hop: crouch, jump, land with a squash.
        case jump
        /// A burst of speed for a couple of seconds.
        case zoomies
        /// Rides a skateboard for a few seconds, fast and without steps.
        case skateboard
        /// Stops for a little dance.
        case dance
        /// Brings out a ball: every free Clawd in the lane plays football.
        case soccer
    }

    /// Animation key for a trick on a mascot's view layer.
    static let trickKey = "clawd.trick"
    /// Seconds between one Clawd's tricks, picked at random each time.
    static let trickInterval: ClosedRange<TimeInterval> = 15...40
    /// States in which a Clawd may show off: not busy, not asleep, and not
    /// already celebrating (the happy sprite jumps on its own; a hop on top
    /// of it would leave the desktop pet's window).
    static let trickStates: Set<ClawdState> = [.idle, .awaiting]
    /// Zoomies: how long and how much faster.
    static let zoomiesDuration: TimeInterval = 1.8
    static let zoomiesBoost: CGFloat = 3
    /// Skateboarding: how long and how much faster than walking.
    static let skateDuration: TimeInterval = 4
    static let skateBoost: CGFloat = 2.2
    static let danceDuration: TimeInterval = 3.2
    /// A goal: the scorer celebrates this long.
    static let celebrationDuration: TimeInterval = 1.6

    /// Sprites for playing, as "<folder>/<file>.gif" under `sprites/`.
    static let skateSprite = "play/clawd-skateboarding.gif"
    static let danceSprite = "play/clawd-dancing.gif"
    static let celebrationSprite = "happy/clawd-party.gif"

    // MARK: - Football

    /// How long a game lasts once the ball comes out.
    static let gameDuration: TimeInterval = 25
    /// The ball's diameter, in GIF pixels (about three of Clawd's units).
    static let ballPixels: CGFloat = 20
    /// A Clawd can't kick again for this long.
    static let kickCooldown: TimeInterval = 0.5

    /// The ball, rolling along a lane. `x` is its centre, `y` its bottom
    /// above the ground, velocities in points per tick. Every constant is in
    /// GIF pixels, times the stage's points per GIF pixel (`scale`).
    struct Ball: Equatable {
        var x: CGFloat
        var y: CGFloat = 0
        var vx: CGFloat = 0
        var vy: CGFloat = 0
    }

    static let ballGravity: CGFloat = 0.25
    /// Share of the rolling speed kept each tick on the ground.
    static let ballFriction: CGFloat = 0.985
    /// Share of the speed kept bouncing off the ground or a lane end.
    static let ballBounce: CGFloat = 0.5
    static let wallBounce: CGFloat = 0.6
    /// Hitting a lane end at least this fast is a goal.
    static let goalSpeed: CGFloat = 2.5

    /// One tick of the ball: gravity, bounces, friction on the ground, and
    /// off the ends of `range` (where its centre may be). Returns whether it
    /// hit an end hard enough to score.
    static func roll(_ ball: Ball, range: ClosedRange<CGFloat>, scale: CGFloat) -> (ball: Ball, goal: Bool) {
        var b = ball
        var goal = false
        b.x += b.vx
        if b.y > 0 || b.vy != 0 {
            b.vy -= ballGravity * scale
            b.y += b.vy
            if b.y <= 0 {
                b.y = 0
                b.vy = abs(b.vy) * ballBounce
                if b.vy < ballGravity * scale * 4 { b.vy = 0 }
            }
        }
        if b.y == 0 { b.vx *= ballFriction }
        if abs(b.vx) < 0.02 * scale { b.vx = 0 }
        if b.x <= range.lowerBound || b.x >= range.upperBound {
            goal = abs(b.vx) >= goalSpeed * scale
            b.x = min(max(b.x, range.lowerBound), range.upperBound)
            b.vx = (b.x <= range.lowerBound ? 1 : -1) * abs(b.vx) * wallBounce
        }
        return (b, goal)
    }

    /// A kick towards `direction`: `power` (0...1) makes it longer and loftier.
    static func kick(_ ball: Ball, direction: CGFloat, power: CGFloat, scale: CGFloat) -> Ball {
        var b = ball
        let p = min(max(power, 0), 1)
        b.vx = (direction < 0 ? -1 : 1) * (2.5 + 2.5 * p) * scale
        b.vy = (0.8 + 2 * p) * scale
        return b
    }

    /// The ball's art: a classic black-and-white football, one character
    /// per pixel.
    static let ballArt = [
        "..KKKK..",
        ".KWWWWK.",
        "KWWBBWWK",
        "KWBBBBWK",
        "KWWBBWWK",
        "KBWWWWBK",
        ".KBWWBK.",
        "..KKKK..",
    ]

    static func ballImage() -> CGImage? {
        let colors: [Character: (UInt8, UInt8, UInt8)] = ["K": (0x37, 0x47, 0x4f), "W": (0xfa, 0xfa, 0xfa), "B": (0x21, 0x21, 0x21)]
        let size = ballArt.count
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for (row, line) in ballArt.enumerated() {
            for (col, char) in line.enumerated() {
                guard let (r, g, b) = colors[char] else { continue }
                let i = (row * size + col) * 4
                pixels[i] = r; pixels[i + 1] = g; pixels[i + 2] = b; pixels[i + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// The pirouette: squeezed to a sliver, mirrored, and back, about the
    /// bottom centre so he spins where he stands.
    static func spin(for layer: CALayer) -> CAAnimation {
        keyframes(for: layer, [(1, 1), (0.08, 1), (-1, 1), (0.08, 1), (1, 1)],
                  times: [0, 0.25, 0.5, 0.75, 1], duration: 0.7, repeats: false)
    }

    /// The hop: anticipation squash, stretched on the way up, `height` points
    /// at the top, and a squash on landing.
    static func jump(for layer: CALayer, height: CGFloat) -> CAAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform")
        let poses: [(sx: CGFloat, sy: CGFloat, lift: CGFloat)] = [
            (1, 1, 0), (1.2, 0.75, 0), (0.88, 1.15, height * 0.7), (1, 1, height),
            (0.9, 1.12, height * 0.6), (1.25, 0.78, 0), (1, 1, 0),
        ]
        animation.values = poses.map {
            NSValue(caTransform3D: CATransform3DConcat(
                squash(sx: $0.sx, sy: $0.sy, size: layer.bounds.size, anchor: layer.anchorPoint),
                CATransform3DMakeTranslation(0, $0.lift, 0)))
        }
        animation.keyTimes = [0, 0.15, 0.35, 0.5, 0.65, 0.85, 1]
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: poses.count - 1)
        animation.duration = 0.75
        animation.isRemovedOnCompletion = true
        return animation
    }

    // MARK: - Throwing

    /// Points per second squared. A Clawd thrown from the Dock to the middle
    /// of a laptop screen is airborne for about a second.
    static let gravity: CGFloat = 2600
    /// Share of the speed kept when bouncing off the ground, walls or ceiling.
    static let bounciness: CGFloat = 0.45
    /// Share of the sideways speed kept on each bounce off the ground.
    static let groundGrip: CGFloat = 0.7
    /// Below this upward speed after a bounce, Clawd stays down.
    static let landingSpeed: CGFloat = 160
    /// Fastest throw, in points per second, so a flick can't fling him into
    /// a blur.
    static let maxThrowSpeed: CGFloat = 3200

    /// A Clawd in the air. `x` is the walking box's left edge, `y` its bottom
    /// above the ground, both in stage points.
    struct Flight: Equatable {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
    }

    /// One physics step. `xRange` holds the box's left edge on the stage and
    /// `maxY` its bottom under the ceiling. Returns where it ended up and
    /// whether it came to rest on the ground.
    static func fly(_ f: Flight, dt: CGFloat, xRange: ClosedRange<CGFloat>,
                    maxY: CGFloat) -> (flight: Flight, landed: Bool) {
        var f = f
        f.vy -= gravity * dt
        f.x += f.vx * dt
        f.y += f.vy * dt
        if f.x < xRange.lowerBound {
            f.x = xRange.lowerBound
            f.vx = abs(f.vx) * bounciness
        } else if f.x > xRange.upperBound {
            f.x = xRange.upperBound
            f.vx = -abs(f.vx) * bounciness
        }
        if f.y > maxY, maxY > 0 {
            f.y = maxY
            f.vy = -abs(f.vy) * bounciness
        }
        guard f.y <= 0 else { return (f, false) }
        f.y = 0
        f.vy = abs(f.vy) * bounciness
        f.vx *= groundGrip
        if f.vy < landingSpeed {
            f.vy = 0
            f.vx = 0
            return (f, true)
        }
        return (f, false)
    }

    /// Release speed from recent pointer positions (oldest first): the
    /// distance covered over the last `window` seconds, capped at
    /// `maxThrowSpeed`. Holding still before letting go drops him in place.
    static func throwVelocity(samples: [(time: TimeInterval, point: NSPoint)],
                              window: TimeInterval = 0.08) -> CGVector {
        guard let last = samples.last else { return .zero }
        let recent = samples.filter { last.time - $0.time <= window }
        guard let first = recent.first, last.time - first.time > 0.005 else { return .zero }
        let dt = CGFloat(last.time - first.time)
        var v = CGVector(dx: (last.point.x - first.point.x) / dt, dy: (last.point.y - first.point.y) / dt)
        let speed = hypot(v.dx, v.dy)
        if speed > maxThrowSpeed {
            v.dx *= maxThrowSpeed / speed
            v.dy *= maxThrowSpeed / speed
        }
        return v
    }

    /// The lane a Clawd landing with its box at `x` belongs to: the one it
    /// stands in, else the nearest.
    static func landingLane(x: CGFloat, width: CGFloat, lanes: [ClosedRange<CGFloat>]) -> Int? {
        let center = x + width / 2
        return lanes.indices.min { a, b in
            distance(center, lanes[a]) < distance(center, lanes[b])
        }
    }

    private static func distance(_ x: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
        x < range.lowerBound ? range.lowerBound - x : x > range.upperBound ? x - range.upperBound : 0
    }

    // MARK: - Squash and stretch

    /// Animation keys on a mascot's view layer.
    static let squeezeKey = "clawd.squeeze"
    static let springKey = "clawd.spring"

    /// A transform scaling a layer of `size` by (sx, sy) about its
    /// bottom centre, so Clawd stays standing where he is, wherever the
    /// layer's anchor point is.
    static func squash(sx: CGFloat, sy: CGFloat, size: CGSize, anchor: CGPoint) -> CATransform3D {
        let dx = size.width / 2 - anchor.x * size.width
        let dy = -anchor.y * size.height
        return CATransform3DConcat(CATransform3DMakeScale(sx, sy, 1),
                                   CATransform3DMakeTranslation((1 - sx) * dx, (1 - sy) * dy, 0))
    }

    /// Compaction: Clawd squeezes down like an accordion and springs back,
    /// over and over, while the conversation is being compacted.
    static func squeeze(for layer: CALayer) -> CAAnimation {
        keyframes(for: layer, [(1, 1), (1.16, 0.66), (1.16, 0.66), (0.94, 1.1), (1, 1), (1, 1)],
                  times: [0, 0.3, 0.55, 0.72, 0.85, 1], duration: 1.4, repeats: true)
    }

    /// Compaction done: one big boing.
    static func pop(for layer: CALayer) -> CAAnimation {
        keyframes(for: layer, [(1.16, 0.66), (0.86, 1.22), (1.06, 0.94), (1, 1)],
                  times: [0, 0.35, 0.7, 1], duration: 0.5, repeats: false)
    }

    /// Touching down after a throw: a quick squash that wobbles out.
    static func landing(for layer: CALayer) -> CAAnimation {
        keyframes(for: layer, [(1.28, 0.68), (0.94, 1.1), (1.03, 0.97), (1, 1)],
                  times: [0, 0.4, 0.75, 1], duration: 0.4, repeats: false)
    }

    private static func keyframes(for layer: CALayer, _ scales: [(CGFloat, CGFloat)], times: [NSNumber],
                                  duration: CFTimeInterval, repeats: Bool) -> CAAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = scales.map {
            NSValue(caTransform3D: squash(sx: $0.0, sy: $0.1, size: layer.bounds.size, anchor: layer.anchorPoint))
        }
        animation.keyTimes = times
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut),
                                          count: max(0, scales.count - 1))
        animation.duration = duration
        animation.repeatCount = repeats ? .infinity : 1
        animation.isRemovedOnCompletion = true
        return animation
    }
}

extension Preferences {
    private static let playfulClawdsKey = "playfulClawds"

    /// Whether Clawds high-five when they meet (on by default).
    static var playfulClawds: Bool {
        get { UserDefaults.standard.object(forKey: playfulClawdsKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: playfulClawdsKey) }
    }
}
