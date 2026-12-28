// Renders assets/demo.gif, the README's hero animation, from the app's own
// sprites, outfits and session colours. Nothing is recorded: a scripted story
// is drawn frame by frame, so every run gives the same GIF. See
// assets/RECORDING.md for how to run it and how to change the story.
//
// usage: make-demo <repoDir> <frames.bgra>            every frame, raw BGRA
//        make-demo <repoDir> <still.png> <seconds>    one frame, to check
import AppKit
import CoreImage

let width = 1200, height = 540
let fps = 20.0, duration = 26.5

// MARK: - The story

/// What a Clawd shows from `at` on. `sprite` is a path in Resources/sprites.
struct Beat { let at: Double; let sprite: String; var outfit: Outfit? }

/// One Clawd: his colour slot, when he's on stage, his sprites, and where he
/// walks (time, centre x on the stage; straight lines in between).
struct Actor {
    let slot: Int
    var small = false
    let on: ClosedRange<Double>
    let beats: [Beat]
    let path: [(Double, CGFloat)]
}

let sleeping = "sleeping/clawd-dozing", waking = "waking/clawd-react-double-jump"
let thinking = "thinking/clawd-thinking", typing = "working/clawd-typing"
let building = "working/clawd-building", carrying = "working/clawd-carrying"
let reading = "idle/clawd-idle-reading", happy = "happy/clawd-happy"
let bubble = "idle/clawd-bubble", asking = "notification/clawd-notification"
let conducting = "idle/clawd-conducting"

let actors: [Actor] = [
    // Orange: the first session.
    Actor(slot: 0, on: -1...99, beats: [
        Beat(at: 0, sprite: sleeping), Beat(at: 1.2, sprite: waking), Beat(at: 2.4, sprite: thinking),
        Beat(at: 3.9, sprite: typing), Beat(at: 5.9, sprite: building), Beat(at: 9.4, sprite: typing),
        Beat(at: 12.6, sprite: happy), Beat(at: 14.0, sprite: bubble),
        Beat(at: 19.7, sprite: happy), Beat(at: 21.3, sprite: conducting),
        Beat(at: 22.0, sprite: conducting, outfit: .santaHat), Beat(at: 25.9, sprite: sleeping),
    ], path: [(0, 130), (1.2, 130), (4.6, 330), (8.2, 110), (10.5, 90), (13, 110), (15.5, 190), (17.5, 110),
              (19.7, 206), (21.3, 206), (22.8, 130), (26.5, 130)]),
    // Green: a second session, which starts three subagents.
    Actor(slot: 1, on: 5.0...25.8, beats: [
        Beat(at: 5.0, sprite: waking), Beat(at: 6.2, sprite: thinking), Beat(at: 8.0, sprite: carrying),
        Beat(at: 13.9, sprite: happy), Beat(at: 15.2, sprite: bubble),
        Beat(at: 19.7, sprite: happy), Beat(at: 21.3, sprite: bubble),
        Beat(at: 22.0, sprite: bubble, outfit: .witchHat),
    ], path: [(5, 480), (8, 290), (10, 240), (12, 300), (14, 260), (16.5, 390), (18, 390), (19.7, 294),
              (21.3, 294), (22.8, 340), (26.5, 340)]),
    Actor(slot: 1, small: true, on: 8.2...13.0, beats: [
        Beat(at: 8.2, sprite: waking), Beat(at: 9.0, sprite: reading), Beat(at: 12.0, sprite: happy),
    ], path: [(8.2, 400), (12, 450), (13, 450)]),
    Actor(slot: 1, small: true, on: 8.7...13.4, beats: [
        Beat(at: 8.7, sprite: waking), Beat(at: 9.5, sprite: typing), Beat(at: 12.4, sprite: happy),
    ], path: [(8.7, 520), (12.4, 590), (13.4, 590)]),
    Actor(slot: 1, small: true, on: 9.2...13.8, beats: [
        Beat(at: 9.2, sprite: waking), Beat(at: 10.0, sprite: building), Beat(at: 12.8, sprite: happy),
    ], path: [(9.2, 660), (12.8, 740), (13.8, 740)]),
    // Purple: a third session, which needs an answer.
    Actor(slot: 2, on: 14.0...25.8, beats: [
        Beat(at: 14.0, sprite: waking), Beat(at: 15.0, sprite: thinking), Beat(at: 16.0, sprite: asking),
        Beat(at: 18.3, sprite: typing), Beat(at: 22.0, sprite: typing, outfit: .partyHat),
    ], path: [(14, 720), (16, 640), (18.3, 640), (20, 590), (22, 610), (26.5, 610)]),
    Actor(slot: 2, small: true, on: 21.8...25.8, beats: [
        Beat(at: 21.8, sprite: reading, outfit: .heart),
    ], path: [(21.8, 480), (26.5, 480)]),
    Actor(slot: 2, small: true, on: 22.0...25.8, beats: [
        Beat(at: 22.0, sprite: thinking, outfit: .topHat),
    ], path: [(22, 755), (26.5, 740)]),
]

let captions: [(Double, String)] = [
    (0, "Clawd naps until you need him"),
    (1.2, "Start a Claude Code session and he wakes up"),
    (2.4, "He shows what Claude is doing, live"),
    (5.0, "Every session gets its own Clawd"),
    (8.2, "Subagents get little ones, in their session's colour"),
    (14.0, "He tells you when Claude needs an answer"),
    (17.2, "Tap him to jump to that terminal"),
    (19.4, "Idle Clawds high-five when they meet"),
    (21.8, "And they dress up for the season"),
]

/// A terminal window: when it opens, its lines, and its status over time.
struct Terminal {
    let name: String, slot: Int, opens: Double
    let lines: [(Double, String)]
    let status: [(Double, String)]
}

let terminals = [
    Terminal(name: "api", slot: 0, opens: 1.2, lines: [
        (1.8, "> fix the login bug"), (3.9, "● Bash(npm test)"), (5.9, "● Edit(src/login.ts)"),
        (9.4, "● Bash(npm test)"), (12.6, "  48 tests passed"), (14.0, "● Fixed. Login works again."),
    ], status: [(1.2, "starting"), (2.4, "thinking"), (3.9, "working"), (12.6, "done"), (14.0, "your turn")]),
    Terminal(name: "web-app", slot: 1, opens: 5.0, lines: [
        (5.6, "> redesign the dashboard"), (8.2, "● Agent(study the layout)"), (8.7, "● Agent(run the tests)"),
        (9.2, "● Agent(build the charts)"), (13.8, "  3 agents finished"), (15.2, "● The new dashboard is ready."),
    ], status: [(5.0, "starting"), (6.2, "thinking"), (8.2, "1 agent"), (8.7, "2 agents"), (9.2, "3 agents"),
                (13.9, "done"), (15.2, "your turn")]),
    Terminal(name: "docs", slot: 2, opens: 14.0, lines: [
        (14.5, "> publish the new guide"), (16.0, "● Bash(git push)"), (16.0, "  Allow this command?"),
        (18.3, "  Allowed"), (21.8, "● Agent(check the links)"), (22.0, "● Agent(proofread)"),
    ], status: [(14.0, "starting"), (15.0, "thinking"), (16.0, "needs you"), (18.3, "working"), (21.8, "2 agents")]),
]
/// The tap: when, on which actor, and the terminal it brings forward.
let tap = (at: 17.4, actor: 5, terminal: 2, until: 19.4)
let curtain = 25.8

// MARK: - Drawing

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
/// Same angles as MascotTroupe.hueAngles.
let hueAngles: [CGFloat] = [0, 2.4, -2.0]
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ci = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])

func tinted(_ image: CIImage, slot: Int) -> CIImage {
    slot == 0 ? image : image.applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: hueAngles[slot]])
}
/// Clawd's body colour in each slot, for the terminals' dots.
let slotColors: [CGColor] = hueAngles.indices.map { slot in
    let pixel = CIImage(color: CIColor(cgColor: rgb(0xDD876C))).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
    var p = [UInt8](repeating: 0, count: 4)
    ci.render(tinted(pixel, slot: slot), toBitmap: &p, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
              format: .RGBA8, colorSpace: nil)
    return rgb(UInt32(p[0]) << 16 | UInt32(p[1]) << 8 | UInt32(p[2]))
}

let repo = URL(fileURLWithPath: CommandLine.arguments[1])

/// A decoded sprite, tinted and with its outfit on.
final class Sprite {
    let frames: [CGImage], delays: [Double], size: NSSize
    init(path: String, slot: Int, outfit: Outfit?) {
        let url = repo.appendingPathComponent("Resources/sprites/\(path).gif")
        guard let decoded = SpriteFrames.decode(url: url, outfit: outfit) else { fatalError("can't read \(url.path)") }
        delays = decoded.delays
        size = decoded.pixelSize
        frames = decoded.frames.indices.map { i in
            let raw: [CIImageOption: Any] = [.colorSpace: NSNull()]
            var image = tinted(CIImage(ioSurface: decoded.frames[i], options: raw), slot: slot)
            if let overlays = decoded.overlays {
                image = CIImage(ioSurface: overlays[i], options: raw).composited(over: image)
            }
            let bounds = CGRect(origin: .zero, size: decoded.pixelSize)
            return ci.createCGImage(image, from: bounds, format: .BGRA8, colorSpace: space)!
        }
    }
    func frame(at time: Double) -> CGImage {
        var t = time.truncatingRemainder(dividingBy: delays.reduce(0, +))
        for (i, delay) in delays.enumerated() {
            if t < delay { return frames[i] }
            t -= delay
        }
        return frames[frames.count - 1]
    }
}
var sprites: [String: Sprite] = [:]
func sprite(_ path: String, _ slot: Int, _ outfit: Outfit?) -> Sprite {
    let key = "\(path)|\(slot)|\(outfit?.rawValue ?? "")"
    if let known = sprites[key] { return known }
    let new = Sprite(path: path, slot: slot, outfit: outfit)
    sprites[key] = new
    return new
}

func current<T>(_ list: [(Double, T)], _ t: Double) -> T? { list.last { $0.0 <= t }?.1 }

func position(_ path: [(Double, CGFloat)], _ t: Double) -> CGFloat {
    guard let next = path.firstIndex(where: { $0.0 > t }) else { return path[path.count - 1].1 }
    guard next > 0 else { return path[0].1 }
    let (a, b) = (path[next - 1], path[next])
    return a.1 + (b.1 - a.1) * CGFloat((t - a.0) / (b.0 - a.0))
}

enum Align { case left, center, right }
func text(_ c: CGContext, _ string: String, _ font: NSFont, _ color: CGColor, x: CGFloat, y: CGFloat, _ align: Align = .left) {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
        .font: font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
    let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    c.textPosition = CGPoint(x: align == .left ? x : align == .center ? x - w / 2 : x - w, y: y)
    CTLineDraw(line, c)
}
func box(_ c: CGContext, _ rect: CGRect, _ radius: CGFloat, fill: CGColor, stroke: CGColor? = nil, line: CGFloat = 2) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    c.addPath(path); c.setFillColor(fill); c.fillPath()
    if let stroke { c.addPath(path); c.setStrokeColor(stroke); c.setLineWidth(line); c.strokePath() }
}
func symbol(_ c: CGContext, _ name: String, center: CGPoint, size: CGFloat) {
    let config = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(cgColor: rgb(0xD8D8DC))!]))
    guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    else { return }
    image.draw(in: CGRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2,
                          width: image.size.width, height: image.size.height))
}

let mono = NSFont.monospacedSystemFont(ofSize: 19, weight: .regular)
let title = NSFont.systemFont(ofSize: 20, weight: .semibold)
let small = NSFont.systemFont(ofSize: 18, weight: .medium)
let captionFont = NSFont.systemFont(ofSize: 30, weight: .semibold)
let logo = NSImage(contentsOf: repo.appendingPathComponent("Resources/touchbar-icon.png"))

let bar = CGRect(x: 20, y: 86, width: 1160, height: 148)
let stage = CGRect(x: 118, y: 100, width: 830, height: 122)

func draw(_ c: CGContext, at t: Double) {
    c.setFillColor(rgb(0x15161B)); c.fill(CGRect(x: 0, y: 0, width: width, height: height))

    for (i, term) in terminals.enumerated() {
        let r = CGRect(x: 20 + CGFloat(i) * 392, y: 258, width: 376, height: 262)
        guard t >= term.opens, t < curtain else {
            box(c, r.insetBy(dx: 1, dy: 1), 12, fill: rgb(0x191A20), stroke: rgb(0x24262E))
            continue
        }
        let status = current(term.status, t) ?? ""
        let front = i == tap.terminal && t >= tap.at + 0.2 && t < tap.until
        let edge = front || status == "needs you" ? slotColors[term.slot] : rgb(0x343741)
        box(c, r.insetBy(dx: 1, dy: 1), 12, fill: rgb(front ? 0x2B2E3A : 0x1F2128), stroke: edge, line: front ? 4 : 2)
        c.setFillColor(slotColors[term.slot]); c.fillEllipse(in: CGRect(x: r.minX + 18, y: r.maxY - 33, width: 14, height: 14))
        text(c, term.name, title, rgb(0xF2F2F5), x: r.minX + 42, y: r.maxY - 33)
        text(c, status, small, status == "needs you" ? slotColors[term.slot] : rgb(0x9A9DAA), x: r.maxX - 18, y: r.maxY - 32, .right)
        c.setFillColor(rgb(0x343741)); c.fill(CGRect(x: r.minX + 2, y: r.maxY - 49, width: r.width - 4, height: 2))
        for (row, line) in term.lines.filter({ $0.0 <= t }).enumerated() {
            let prompt = line.1.hasPrefix(">")
            // The prompt is typed; everything else appears at once.
            let shown = prompt ? String(line.1.prefix(2 + Int((t - line.0) * 45))) : line.1
            text(c, shown, mono, rgb(prompt ? 0xF2F2F5 : line.1.hasSuffix("?") ? 0xE8B65A : line.1.hasPrefix(" ") ? 0x8FBF8F : 0xB9BCC8),
                 x: r.minX + 18, y: r.maxY - 82 - CGFloat(row) * 32)
        }
    }

    // The Touch Bar: esc, Clawd's stage, the Control Strip.
    box(c, bar, 18, fill: rgb(0x000000), stroke: rgb(0x3A3C44))
    box(c, CGRect(x: 36, y: 104, width: 70, height: 112), 10, fill: rgb(0x26272C))
    text(c, "esc", small, rgb(0xD8D8DC), x: 71, y: 154, .center)
    box(c, CGRect(x: 960, y: 104, width: 204, height: 112), 10, fill: rgb(0x26272C))
    for (i, name) in ["sun.max.fill", "speaker.wave.2.fill"].enumerated() {
        symbol(c, name, center: CGPoint(x: 996 + CGFloat(i) * 58, y: 160), size: 24)
    }
    logo?.draw(in: CGRect(x: 1090, y: 130, width: 60, height: 60))

    c.saveGState()
    c.clip(to: stage)
    for actor in actors where actor.on.contains(t) {
        guard let beat = actor.beats.last(where: { $0.at <= t }) else { continue }
        let s = sprite(beat.sprite, actor.slot, beat.outfit)
        let scale: CGFloat = actor.small ? 0.75 : 1   // Metrics.subagentScale
        let size = CGSize(width: s.size.width * scale, height: s.size.height * scale)
        let fade = min(1, (t - actor.on.lowerBound) / 0.3, (actor.on.upperBound - t) / 0.3)
        c.setAlpha(CGFloat(max(0, fade)))
        c.interpolationQuality = actor.small ? .high : .none
        let x = (stage.minX + position(actor.path, t) - size.width / 2).rounded()
        c.draw(s.frame(at: t - beat.at), in: CGRect(x: x, y: stage.minY, width: size.width, height: size.height))
    }
    c.restoreGState()

    // The finger: a dot that lands on Clawd, and a ring that spreads.
    let since = t - tap.at
    if since > -0.3, since < 0.6 {
        let center = CGPoint(x: stage.minX + position(actors[tap.actor].path, t), y: stage.minY + 40)
        let alpha = CGFloat(since < 0 ? 1 + since / 0.3 : 1 - since / 0.6)
        c.setFillColor(rgb(0xFFFFFF, 0.55 * alpha))
        c.fillEllipse(in: CGRect(x: center.x - 20, y: center.y - 20, width: 40, height: 40))
        if since > 0 {
            let r = 20 + CGFloat(since) * 70
            c.setStrokeColor(rgb(0xFFFFFF, alpha)); c.setLineWidth(4)
            c.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
    }

    let caption = t >= curtain ? captions[0].1 : current(captions, t) ?? ""
    text(c, caption, captionFont, rgb(0xF2F2F5), x: CGFloat(width) / 2, y: 34, .center)
}

@main enum MakeDemo {
    static func main() throws {
        let args = CommandLine.arguments
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        if args.count > 3, let t = Double(args[3]) {
            draw(c, at: t)
            try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: args[2]))
            return
        }
        FileManager.default.createFile(atPath: args[2], contents: nil)
        let out = try FileHandle(forWritingTo: URL(fileURLWithPath: args[2]))
        for i in 0..<Int(duration * fps) {
            try autoreleasepool {
                draw(c, at: Double(i) / fps)
                try out.write(contentsOf: Data(bytes: c.data!, count: width * height * 4))
            }
        }
        try out.close()
    }
}
