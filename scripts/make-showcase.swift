// Renders the showcase GIFs for the newer Clawds from the app's own sprites,
// session colours and walking legs, frame by frame (nothing is recorded):
//
//   assets/new-clawds.gif   the original sprites, each with its name
//   assets/colours.gif      the sixteen session colours, walking
//   assets/playtime.gif     football with a goal, a skateboard, a dance
//
// usage: make-showcase <repoDir>      (or `make showcase`)
import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

let repo = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let sprites = repo.appendingPathComponent("Resources/sprites")
let assets = repo.appendingPathComponent("assets")
let fps = 20.0
let ci = CIContext()
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

// MARK: - Sprites

/// A sprite's frames as images in one colour, and their timing.
struct Clip {
    let images: [CGImage]
    let delays: [Double]
    var duration: Double { delays.reduce(0, +) }

    /// The frame showing `t` seconds into the loop.
    func image(at t: Double) -> CGImage {
        var time = t.truncatingRemainder(dividingBy: duration)
        if time < 0 { time += duration }
        for (image, delay) in zip(images, delays) {
            if time < delay { return image }
            time -= delay
        }
        return images[images.count - 1]
    }
}

var clips: [String: Clip] = [:]

/// `path` ("<folder>/<name>", no extension) in session colour `slot`,
/// walking (feet stepping) if asked.
func clip(_ path: String, slot: Int = 0, walking: Bool = false) -> Clip {
    let key = "\(path)#\(slot)#\(walking)"
    if let cached = clips[key] { return cached }
    let url = sprites.appendingPathComponent(path + ".gif")
    guard let frames = SpriteFrames.decode(url: url, walking: walking) else { fatalError("no sprite \(path)") }
    let color = ClawdColor.forSlot(slot)
    let images = frames.frames.map { surface -> CGImage in
        let image = color.apply(to: CIImage(ioSurface: surface))
        return ci.createCGImage(image, from: CGRect(origin: .zero, size: frames.pixelSize))!
    }
    let made = Clip(images: images, delays: frames.delays)
    clips[key] = made
    return made
}

// MARK: - Drawing

func canvas(_ width: Int, _ height: Int, background: CGColor) -> CGContext {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(background)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.interpolationQuality = .none
    return context
}

/// `image` standing on `groundY`, centred on `centerX`, scaled by `scale`.
func draw(_ image: CGImage, in context: CGContext, centerX: CGFloat, groundY: CGFloat, scale: CGFloat = 1) {
    let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
    context.draw(image, in: CGRect(x: (centerX - w / 2).rounded(), y: groundY.rounded(), width: w.rounded(), height: h.rounded()))
}

func text(_ string: String, in context: CGContext, centerX: CGFloat, y: CGFloat, size: CGFloat = 13,
          color: NSColor = NSColor(white: 0.25, alpha: 1), bold: Bool = false) {
    let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    context.textPosition = CGPoint(x: centerX - CGFloat(width) / 2, y: y)
    CTLineDraw(line, context)
}

/// Writes `frames` as a looping GIF at `fps`.
func writeGIF(_ frames: [CGImage], to name: String) {
    let url = assets.appendingPathComponent(name)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil)!
    CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let delay = 1 / fps
    for frame in frames {
        CGImageDestinationAddImage(destination, frame, [kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
    }
    CGImageDestinationFinalize(destination)
    let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    print("wrote assets/\(name): \(frames.count) frames, \(bytes / 1024) KB")
}

let paper = CGColor(red: 0.96, green: 0.95, blue: 0.93, alpha: 1)
let ground = CGColor(red: 0.80, green: 0.78, blue: 0.74, alpha: 1)

// MARK: - 1. The new Clawds

func renderNewClawds() {
    let cast: [(path: String, name: String, shows: String)] = [
        ("sleeping/clawd-sleepwalking", "Sleepwalking", "sleeping"),
        ("sleeping/clawd-sleepwalking-teddy", "Teddy bear", "sleeping"),
        ("idle/clawd-juggling", "Juggling", "idle"),
        ("working/clawd-searching", "Searching", "Grep, Glob, web"),
        ("happy/clawd-party", "Party", "happy, goals"),
        ("notification/clawd-waving", "Waving", "asking"),
        ("error/clawd-dizzy", "Dizzy", "error"),
        ("thinking/clawd-pondering", "Pondering", "thinking"),
        ("play/clawd-skateboarding", "Skateboard", "trick"),
        ("play/clawd-dancing", "Dancing", "trick"),
    ]
    let columns = 5, cellW = 190, cellH = 180
    let width = columns * cellW, height = 2 * cellH
    var frames: [CGImage] = []
    for i in 0..<Int(4.8 * fps) {
        let t = Double(i) / fps
        let context = canvas(width, height, background: paper)
        for (index, member) in cast.enumerated() {
            let column = index % columns, row = index / columns
            let cx = CGFloat(column * cellW + cellW / 2), base = CGFloat(height - (row + 1) * cellH)
            draw(clip(member.path).image(at: t), in: context, centerX: cx, groundY: base + 44, scale: 0.85)
            text(member.name, in: context, centerX: cx, y: base + 22, size: 14, bold: true)
            text(member.shows, in: context, centerX: cx, y: base + 6, size: 11, color: NSColor(white: 0.45, alpha: 1))
        }
        frames.append(context.makeImage()!)
    }
    writeGIF(frames, to: "new-clawds.gif")
}

// MARK: - 2. Sixteen colours, walking

func renderColours() {
    let columns = 8, cellW = 118, cellH = 120
    let width = columns * cellW, height = 2 * cellH
    let walkers = ["idle/clawd-idle-reading", "working/clawd-typing", "thinking/clawd-thinking", "idle/clawd-headphones-groove"]
    var frames: [CGImage] = []
    for i in 0..<Int(3.0 * fps) {
        let t = Double(i) / fps
        let context = canvas(width, height, background: paper)
        for (slot, color) in ClawdColor.palette.enumerated() {
            let column = slot % columns, row = slot / columns
            let cx = CGFloat(column * cellW + cellW / 2), base = CGFloat(height - (row + 1) * cellH)
            let sprite = clip(walkers[slot % walkers.count], slot: slot, walking: true)
            draw(sprite.image(at: t + Double(slot) * 0.37), in: context, centerX: cx, groundY: base + 26, scale: 0.62)
            text(color.name, in: context, centerX: cx, y: base + 8, size: 12)
        }
        frames.append(context.makeImage()!)
    }
    writeGIF(frames, to: "colours.gif")
}

// MARK: - 3. Playtime

func renderPlaytime() {
    let width = 980, height = 230, floor: CGFloat = 34
    let duration = 9.0
    let scale: CGFloat = 0.8
    let tick = 1.0 / 30

    // Football between orange and purple, on the middle of the stage.
    let pitch: ClosedRange<CGFloat> = 250...720
    var ball = MascotPlay.Ball(x: 470)
    var players: [(slot: Int, x: CGFloat, nextKick: Double, sprite: String)] = [
        (0, 330, 0, "idle/clawd-idle-reading"), (2, 640, 0, "idle/clawd-headphones-groove")]
    var celebrating: (player: Int, until: Double)?
    var lastKicker: Int?
    var spin: CGFloat = 0
    var seed: UInt64 = 7
    func random() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }

    let ballArt: CGImage = {
        let size = MascotPlay.ballArt.count, pixels = 20
        let context = canvas(pixels, pixels, background: CGColor(gray: 0, alpha: 0))
        context.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        context.draw(MascotPlay.ballImage()!, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        _ = size
        return context.makeImage()!
    }()

    var frames: [CGImage] = []
    var simTime = 0.0
    for i in 0..<Int(duration * fps) {
        let t = Double(i) / fps
        // Run the football at 30 ticks a second up to this frame.
        while simTime < t {
            simTime += tick
            let before = ball.x
            let (next, goal) = MascotPlay.roll(ball, range: (pitch.lowerBound + 10)...(pitch.upperBound - 10), scale: 1)
            ball = next
            spin += ball.x - before
            if goal, let kicker = lastKicker, celebrating == nil {
                print(String(format: "goal at %.1fs by player %d", simTime, kicker))
                celebrating = (kicker, simTime + 1.6)
                lastKicker = nil
            }
            if let c = celebrating, simTime >= c.until { celebrating = nil }
            for index in players.indices where celebrating?.player != index {
                let offset = ball.x - players[index].x
                let step: CGFloat = 1.9
                if abs(offset) > 4 { players[index].x += offset > 0 ? step : -step }
                players[index].x = min(max(players[index].x, pitch.lowerBound + 30), pitch.upperBound - 30)
                if abs(offset) < 38, ball.y < 20, simTime >= players[index].nextKick {
                    // Near the end, one shot is hard enough for a goal.
                    let power = simTime > 5.5 && simTime < 6.2 ? 1 : random() * 0.7
                    ball = MascotPlay.kick(ball, direction: offset == 0 ? 1 : offset, power: power, scale: 1.25)
                    players[index].nextKick = simTime + 0.6
                    lastKicker = index
                }
            }
            // Personal space, as in the app: whoever kicked last (else
            // whoever is farther from the ball) gives way, so both get a go.
            let gap = players[1].x - players[0].x
            if abs(gap) < 70 {
                let farther = lastKicker ?? (abs(ball.x - players[0].x) > abs(ball.x - players[1].x) ? 0 : 1)
                let other = 1 - farther
                players[farther].x = players[other].x + (players[farther].x < players[other].x ? -70 : 70)
                players[farther].x = min(max(players[farther].x, pitch.lowerBound + 30), pitch.upperBound - 30)
            }
        }

        let context = canvas(width, height, background: paper)
        context.setFillColor(ground)
        context.fill(CGRect(x: 0, y: 0, width: width, height: Int(floor) - 2))

        // Sleepwalker on the far left, barely moving.
        draw(clip("sleeping/clawd-sleepwalking", slot: 11).image(at: t), in: context,
             centerX: 70 + CGFloat(t) * 6, groundY: floor, scale: scale)
        // Dancer on the far right.
        draw(clip("play/clawd-dancing", slot: 4).image(at: t), in: context, centerX: 880, groundY: floor, scale: scale)
        // The players, the ball, and a celebration.
        for (index, player) in players.enumerated() {
            let sprite = celebrating?.player == index
                ? clip("happy/clawd-party", slot: player.slot)
                : clip(player.sprite, slot: player.slot, walking: true)
            draw(sprite.image(at: t + Double(index)), in: context, centerX: player.x, groundY: floor, scale: scale)
        }
        let quarters = (spin / (CGFloat.pi * 20 / 4)).rounded(.down)
        context.saveGState()
        context.translateBy(x: ball.x, y: floor + ball.y + 10)
        context.rotate(by: -quarters * .pi / 2)
        context.draw(ballArt, in: CGRect(x: -10, y: -10, width: 20, height: 20))
        context.restoreGState()
        // A skater crossing in front of everyone, twice.
        let lap = (t / 4.5).truncatingRemainder(dividingBy: 1)
        draw(clip("play/clawd-skateboarding", slot: 1).image(at: t), in: context,
             centerX: -90 + CGFloat(lap) * CGFloat(width + 180), groundY: floor - 6, scale: scale)
        frames.append(context.makeImage()!)
    }
    writeGIF(frames, to: "playtime.gif")
}

@main
enum Showcase {
    static func main() {
        renderNewClawds()
        renderColours()
        renderPlaytime()
    }
}
