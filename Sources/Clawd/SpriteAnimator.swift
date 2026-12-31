import AppKit
import QuartzCore

/// Loads sprite GIFs from per-state subdirectories in the bundle Resources/sprites/.
/// Each state has a *pool* of one or more GIFs; on state change, round-robin picks
/// the next pool member so Clawd visually varies even when the state hasn't.
///
/// Playback: each GIF is decoded once and shared by every mascot
/// (`SpriteFrameCache`), and its frames play as a Core Animation keyframe animation of the image view's own
/// layer `contents`. The render server runs it, so animating Clawds cost the
/// app no CPU per frame. (Letting NSImageView play GIFs itself decoded and
/// redrew every frame of every mascot on the main thread.) The image view
/// stays the mascot's view for layout, tints (`contentFilters`) and fades,
/// but is given no image.
///
/// Directory layout in bundle: Contents/Resources/sprites/<state>/*.gif
final class SpriteAnimator {
    private let imageView: NSImageView
    /// Shows the outfit (see `SpriteFrames.overlays`) over the sprite. Kept
    /// out of `imageView` so its tint doesn't reach the outfit.
    private let overlayView: NSView?
    /// What Clawd wears, asked on every sprite change so a season starts or
    /// ends at the next one.
    private let outfit: () -> Outfit?
    private let frameCache: SpriteFrameCache
    private let bundle: Bundle
    /// The sprite on screen, held so the cache keeps it while it shows.
    private var currentFrames: SpriteFrames?
    private var pools: [ClawdState: [URL]] = [:]
    private var poolCursors: [ClawdState: Int] = [:]
    private var currentState: ClawdState?

    /// Cross-fade duration between state changes. ~150ms reads as "alive but not jarring".
    private let fadeDuration: CFTimeInterval = 0.15

    /// v2: Tools that get a specific sprite during `.working`. Path is relative to
    /// `Bundle.main/sprites/`. Tools NOT in this map fall back to round-robin in
    /// the `.working` pool — forward-compat for any new Claude Code tool.
    ///
    /// Bash → typing (keyboard), Write/Edit → building (hammer + hard hat),
    /// Read → idle-reading (reused from idle pool, no asset duplication).
    private static let toolSpriteOverrides: [String: String] = [
        "Bash":  "working/clawd-typing.gif",
        "Write": "working/clawd-building.gif",
        "Edit":  "working/clawd-building.gif",
        "Read":  "idle/clawd-idle-reading.gif",
        // Looking for something: the magnifying glass.
        "Grep":      "working/clawd-searching.gif",
        "Glob":      "working/clawd-searching.gif",
        "WebSearch": "working/clawd-searching.gif",
        "WebFetch":  "working/clawd-searching.gif",
        // Context compaction (PreCompact): tidying up the conversation.
        StateMachine.compactTool: "working/clawd-sweeping.gif",
    ]

    /// v2: States that always show one specific sprite, bypassing the per-state
    /// pool (which may not exist). `.awaiting` reuses `idle/clawd-bubble.gif`
    /// because the thought-bubble pose reads as "expecting a reply." `.asking`
    /// (v2.5) uses `notification/clawd-notification.gif` (the lightbulb pose) —
    /// "I have something for you" is the natural fit for blocking-on-user signals.
    private static let stateSpriteOverrides: [ClawdState: String] = [
        .awaiting: "idle/clawd-bubble.gif",
        .asking:   "notification/clawd-notification.gif",
    ]

    /// Pixel size of the GIF on screen now. TouchBarController draws every
    /// sprite at one fixed scale (points per GIF pixel) so Clawd is the same size
    /// in every state, whatever props each GIF has around him.
    private(set) var currentSpriteSize: NSSize = .zero

    /// `overlayView`, if given, should cover `imageView` exactly. `outfit`,
    /// `frameCache` and `bundle` (whose Resources hold `sprites/`) are for
    /// tests; the app uses the defaults.
    init(imageView: NSImageView, overlayView: NSView? = nil,
         outfit: @escaping () -> Outfit? = { Outfit.current() },
         frameCache: SpriteFrameCache = .shared, bundle: Bundle = .main) {
        self.imageView = imageView
        self.overlayView = overlayView
        self.outfit = outfit
        self.frameCache = frameCache
        self.bundle = bundle
        imageView.wantsLayer = true  // frames play on the layer; also needed for CATransition
        imageView.image = nil
        imageView.animates = false
        // Frames fill the layer, which has the GIF's aspect (the stage sizes
        // the view from `currentSpriteSize`). Magnified pixels stay square;
        // minified ones (the Touch Bar draws a GIF pixel as half a pixel) stay
        // filtered, as NSImageView drew them. A stage may set nearest for both.
        imageView.layer?.contentsGravity = .resizeAspect
        imageView.layer?.magnificationFilter = .nearest
        if let overlayView {
            overlayView.wantsLayer = true
            overlayView.layer?.contentsGravity = .resizeAspect
            overlayView.layer?.magnificationFilter = .nearest
        }
        loadPools()
    }

    /// Swap the displayed sprite to a sprite picked for (state, tool). Cross-fades
    /// unless `animated == false` or this is the first set call.
    ///
    /// Pick order (v2):
    ///   1. Tool-specific override (only when state == .working)
    ///   2. State-level override (e.g., .awaiting → idle/clawd-bubble.gif)
    ///   3. Round-robin in the per-state pool (v1 behavior, default)
    /// `walking` asks for the version whose feet step (`WalkingLegs`), for a
    /// Clawd on the move.
    ///
    /// `inUse` counts the sprites other Clawds on the stage show now (by
    /// `currentSpritePath`): the pick is the first candidate nobody shows,
    /// else the one fewest show. When it has to repeat one, it starts at a
    /// random point of the loop, so the two at least don't move in step.
    func set(state: ClawdState, tool: String? = nil, animated: Bool = true, walking: Bool = false,
             inUse: [String: Int] = [:]) {
        let options = candidates(state: state, tool: tool)
        guard let path = Self.pick(options, inUse: inUse), let url = bundledURL(forSpritePath: path) else {
            FileHandle.standardError.write(Data(
                "clawd-touchbar: no sprites in pool for state \(state.rawValue)\n".utf8
            ))
            return
        }
        FileHandle.standardOutput.write(Data(
            "clawd-touchbar: sprite -> \(path) (state=\(state.rawValue)\(tool.map { ", tool=\($0)" } ?? ""))\n".utf8
        ))
        show(url, animated: animated, walking: walking, offset: (inUse[path] ?? 0) > 0)
        currentSpritePath = path
        currentState = state
    }

    /// The first of `options` nobody else shows, else the least shown
    /// (earliest on a tie).
    static func pick(_ options: [String], inUse: [String: Int]) -> String? {
        options.enumerated().min { a, b in
            let (ca, cb) = (inUse[a.element] ?? 0, inUse[b.element] ?? 0)
            return ca != cb ? ca < cb : a.offset < b.offset
        }?.element
    }

    /// Sprites that can show `state` (and `tool`), best first, as
    /// "<folder>/<file>.gif" paths:
    ///
    /// 1. The tool's own sprite while working (Bash types), then the rest of
    ///    the working pool.
    /// 2. The state's own sprite where it has one (asking waves the
    ///    lightbulb, awaiting blows a bubble), then its alternates: the other
    ///    notification sprites for asking, the idle pool for awaiting.
    /// 3. The state's pool, starting where this Clawd's round-robin got to,
    ///    so the same animation doesn't repeat in a row.
    func candidates(state: ClawdState, tool: String?) -> [String] {
        func pool(_ state: ClawdState) -> [String] {
            let urls = pools[state] ?? []
            guard !urls.isEmpty else { return [] }
            let cursor = poolCursors[state] ?? 0
            poolCursors[state] = (cursor + 1) % urls.count
            return (urls[cursor...] + urls[..<cursor]).map { "\(state.rawValue)/\($0.lastPathComponent)" }
        }
        var first: [String] = []
        var rest: [String]
        if state == .working, let tool, let path = Self.toolSpriteOverrides[tool] {
            first = [path]
            rest = pool(.working)
        } else if let path = Self.stateSpriteOverrides[state] {
            first = [path]
            rest = pool(Self.alternates[state] ?? state)
        } else {
            rest = pool(state)
        }
        var seen = Set<String>()
        return (first + rest).filter { seen.insert($0).inserted }
    }

    /// Where a state with its own sprite finds others to show instead.
    private static let alternates: [ClawdState: ClawdState] = [
        .asking: .notification,
        .awaiting: .idle,
    ]

    /// The sprite on screen, as "<folder>/<file>.gif".
    private(set) var currentSpritePath: String?

    /// Shows one sprite by its "<folder>/<file>.gif" path under `sprites/`,
    /// whatever the state: what Clawd does while playing (skateboarding,
    /// dancing, celebrating a goal). The next `set(state:)` replaces it.
    func set(sprite path: String, animated: Bool = true) {
        guard let url = bundledURL(forSpritePath: path) else {
            FileHandle.standardError.write(Data("clawd-touchbar: missing sprite \(path)\n".utf8))
            return
        }
        show(url, animated: animated)
        currentSpritePath = path
    }

    /// The sprite on screen moves its feet as Clawd walks.
    var currentLegsWalk: Bool { currentFrames?.legsWalk ?? false }

    /// `offset` starts the loop at a random point instead of its first frame.
    private func show(_ url: URL, animated: Bool, walking: Bool = false, offset: Bool = false) {

        guard let sprite = frameCache.frames(at: url, outfit: overlayView == nil ? nil : outfit(), walking: walking) else {
            FileHandle.standardError.write(Data(
                "clawd-touchbar: could not decode sprite \(url.lastPathComponent)\n".utf8
            ))
            return
        }
        // Updated before the frames change so the walk timer's next tick
        // (within ~30ms) lays the view out at the new sprite's size.
        currentSpriteSize = sprite.pixelSize
        currentFrames = sprite
        guard let layer = imageView.layer else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if animated, currentState != nil {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = fadeDuration
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(transition, forKey: kCATransition)
        }
        // The animation, restarted from frame 0 as a new image was in
        // NSImageView, is what shows. (AppKit may reset the model contents.)
        layer.contents = sprite.frames.first
        let frames = sprite.animation()
        if offset { frames.timeOffset = Double.random(in: 0..<max(sprite.duration, 0.001)) }
        layer.add(frames, forKey: Self.framesKey)
        // Added in the same transaction, the outfit starts on the same frame.
        if let overlay = overlayView?.layer {
            if animated, currentState != nil {
                let transition = CATransition()
                transition.type = .fade
                transition.duration = fadeDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                overlay.add(transition, forKey: kCATransition)
            }
            if let overlays = sprite.overlays {
                overlay.contents = overlays.first
                let hats = sprite.animation(of: overlays)
                hats.timeOffset = frames.timeOffset
                overlay.add(hats, forKey: Self.framesKey)
            } else {
                overlay.removeAnimation(forKey: Self.framesKey)
                overlay.contents = nil
            }
        }
        CATransaction.commit()
    }

    private static let framesKey = "clawd.frames"

    /// Resolve a "<state>/<filename>.gif" path inside the bundle's sprites/ tree.
    private func bundledURL(forSpritePath path: String) -> URL? {
        let parts = path.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let subdir = "sprites/\(parts[0])"
        let filename = (parts[1] as NSString).deletingPathExtension
        let ext = (parts[1] as NSString).pathExtension
        return bundle.url(forResource: filename, withExtension: ext, subdirectory: subdir)
    }

    /// Walks the bundle's sprites/ subdirectories and builds the state → URL list mapping.
    /// States covered by `stateSpriteOverrides` are intentionally skipped — they're
    /// served by the override map, not a per-state pool. Missing directories for
    /// non-override states are warnings; the state will log when set(state:) is called.
    private func loadPools() {
        for state in ClawdState.allCases where Self.stateSpriteOverrides[state] == nil {
            let subdir = "sprites/\(state.rawValue)"
            guard let urls = bundle.urls(forResourcesWithExtension: "gif", subdirectory: subdir) else {
                FileHandle.standardError.write(Data(
                    "clawd-touchbar: missing bundle subdir \(subdir)\n".utf8
                ))
                continue
            }
            pools[state] = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        let total = pools.values.map(\.count).reduce(0, +)
        let overrideCount = Self.stateSpriteOverrides.count
        FileHandle.standardOutput.write(Data(
            "clawd-touchbar: loaded \(total) sprites across \(pools.count) state pools + \(overrideCount) override states\n".utf8
        ))
    }
}
