import AppKit
import CoreImage

/// Walking and hit-testing rules shared by every stage, free of views so
/// tests can drive them. All x values are a mascot's walking-box left edge.
enum MascotWalk {
    /// Where a mascot `width` wide may stand in `lane`. A lane narrower than
    /// the mascot pins it to the lane's centre.
    static func bounds(width: CGFloat, lane: ClosedRange<CGFloat>) -> ClosedRange<CGFloat> {
        let maxX = lane.upperBound - width
        if maxX >= lane.lowerBound { return lane.lowerBound...maxX }
        let centred = (lane.lowerBound + lane.upperBound - width) / 2
        return centred...centred
    }

    /// One walking step, turning around at the lane's ends.
    static func step(x: CGFloat, direction: CGFloat, speed: CGFloat, width: CGFloat,
                     lane: ClosedRange<CGFloat>) -> (x: CGFloat, direction: CGFloat) {
        let range = bounds(width: width, lane: lane)
        let next = x + speed * direction
        if next >= range.upperBound { return (range.upperBound, -1) }
        if next <= range.lowerBound { return (range.lowerBound, 1) }
        return (next, direction)
    }

    /// The sprite's frame: centred on the walking box, standing on `groundY`,
    /// and kept inside the lane when it fits (props such as bubbles and
    /// confetti make some sprites much wider than the box), else at least
    /// inside `stage`, so it isn't cut off at the screen edge.
    static func spriteFrame(boxX: CGFloat, boxWidth: CGFloat, spriteSize: NSSize,
                            lane: ClosedRange<CGFloat>, stage: ClosedRange<CGFloat>? = nil,
                            groundY: CGFloat = 0) -> NSRect {
        var x = boxX + boxWidth / 2 - spriteSize.width / 2
        for bounds in [lane, stage].compactMap({ $0 })
        where spriteSize.width <= bounds.upperBound - bounds.lowerBound {
            x = min(max(x, bounds.lowerBound), bounds.upperBound - spriteSize.width)
            break
        }
        return NSRect(x: x, y: groundY, width: spriteSize.width, height: spriteSize.height)
    }

    /// Touch Bar taps only have an x that matters: the mascot whose frame,
    /// widened by `slop`, covers it. The closest centre wins.
    static func hit(x: CGFloat, frames: [String: NSRect], slop: CGFloat) -> String? {
        frames
            .filter { _, frame in frame.minX - slop <= x && x <= frame.maxX + slop }
            .min { abs($0.value.midX - x) < abs($1.value.midX - x) }?
            .key
    }

    /// The mascot whose box contains `point`; the closest centre wins.
    static func hit(point: NSPoint, boxes: [String: NSRect]) -> String? {
        func distance(_ r: NSRect) -> CGFloat { hypot(r.midX - point.x, r.midY - point.y) }
        return boxes
            .filter { $0.value.contains(point) }
            .min { distance($0.value) < distance($1.value) }?
            .key
    }

    /// Lanes for mascots standing at `xs` when the lanes change: everyone is
    /// dealt out again, left to right, each to the lane with the most room per
    /// mascot so far. Keeping old lane numbers instead piled everyone into
    /// lane 0 after switching from one lane (Along the Dock) to two.
    static func distribute(xs: [CGFloat], lanes: [ClosedRange<CGFloat>]) -> [Int] {
        guard !lanes.isEmpty else { return xs.map { _ in 0 } }
        var counts = Array(repeating: 0, count: lanes.count)
        var result = Array(repeating: 0, count: xs.count)
        for i in xs.indices.sorted(by: { xs[$0] < xs[$1] }) {
            let lane = pickLane(lanes: lanes, counts: counts) ?? 0
            counts[lane] += 1
            result[i] = lane
        }
        return result
    }

    /// The neighbouring lane a mascot that just reached the `upper` (or lower)
    /// end of `lane` hops to, as if walking behind the Dock: only when that
    /// lane has fewer mascots, so lanes even out and a lone Clawd roams both
    /// sides. Lanes are ordered left to right.
    static func hop(from lane: Int, upper: Bool, counts: [Int]) -> Int? {
        let target = upper ? lane + 1 : lane - 1
        guard counts.indices.contains(target), counts.indices.contains(lane),
              counts[target] < counts[lane] else { return nil }
        return target
    }

    /// One Clawd on a lane, as far as personal space goes.
    struct Body {
        /// The walking box's left edge.
        var x: CGFloat
        var width: CGFloat
        var direction: CGFloat
        /// Points from the centre to the fingertips (`MascotPlay.Walker.reach`).
        var reach: CGFloat
        /// Strolling: turns back rather than walk into a neighbour.
        var walks: Bool
        /// Standing still (asleep): steps aside from a neighbour on top of it.
        var standsStill: Bool
        /// Where its box may stand (`bounds(width:lane:)`).
        var bounds: ClosedRange<CGFloat>

        var centerX: CGFloat { x + width / 2 }
    }

    /// Personal space on one lane. Two neighbours closer than arm's length
    /// (centre to centre, the distance at which they'd high-five) don't walk
    /// through each other: a walker heading into its neighbour turns back, and
    /// one standing still steps `push` points away, staying in its bounds.
    /// Returns the indices that stepped aside, which are still sorting
    /// themselves out. A lane too full for everyone keeps them squeezed in.
    @discardableResult
    static func keepApart(_ bodies: inout [Body], push: CGFloat) -> Set<Int> {
        let order = bodies.indices.sorted { bodies[$0].centerX < bodies[$1].centerX }
        var stepped = Set<Int>()
        for (l, r) in zip(order, order.dropFirst()) {
            guard bodies[r].centerX - bodies[l].centerX < bodies[l].reach + bodies[r].reach else { continue }
            if bodies[l].walks, bodies[l].direction > 0 { bodies[l].direction = -1 }
            if bodies[r].walks, bodies[r].direction < 0 { bodies[r].direction = 1 }
            if bodies[l].standsStill {
                let x = max(bodies[l].bounds.lowerBound, bodies[l].x - push)
                if x != bodies[l].x { bodies[l].x = x; stepped.insert(l) }
            }
            if bodies[r].standsStill {
                let x = min(bodies[r].bounds.upperBound, bodies[r].x + push)
                if x != bodies[r].x { bodies[r].x = x; stepped.insert(r) }
            }
        }
        return stepped
    }

    /// Where a newcomer stands in `range` (its box's bounds), given where
    /// everyone already in the lane stands (`others`, as box left edges for a
    /// box the newcomer's size): at the end or in the middle of the widest
    /// gap, as far as possible from everyone. nil for an empty lane.
    static func roomiestSpot(in range: ClosedRange<CGFloat>, others: [CGFloat]) -> CGFloat? {
        let xs = others.map { min(max($0, range.lowerBound), range.upperBound) }.sorted()
        guard let first = xs.first, let last = xs.last else { return nil }
        var best = (x: range.lowerBound, room: first - range.lowerBound)
        if range.upperBound - last > best.room { best = (range.upperBound, range.upperBound - last) }
        for (a, b) in zip(xs, xs.dropFirst()) where (b - a) / 2 > best.room {
            best = ((a + b) / 2, (b - a) / 2)
        }
        return best.x
    }

    /// Lane for a newcomer: the one with the most room per mascot.
    static func pickLane(lanes: [ClosedRange<CGFloat>], counts: [Int]) -> Int? {
        lanes.indices.max { a, b in
            let roomA = (lanes[a].upperBound - lanes[a].lowerBound) / CGFloat((counts.indices.contains(a) ? counts[a] : 0) + 1)
            let roomB = (lanes[b].upperBound - lanes[b].lowerBound) / CGFloat((counts.indices.contains(b) ? counts[b] : 0) + 1)
            return roomA < roomB
        }
    }
}

/// The walking Clawds inside one view: sprites, tints, walking and
/// hit-testing. The Touch Bar stage and the desktop pet window each own one,
/// with their own `Metrics`; everything else is shared.
final class MascotTroupe {

    struct Metrics {
        /// Every sprite is drawn at this many points per GIF pixel. All
        /// upstream sprites draw Clawd at the same pixel size, so one fixed
        /// scale keeps him the same size in every state.
        var pointsPerSpritePixel: CGFloat
        /// A session mascot's walking box: spacing, walking bounds, and the
        /// click target on the desktop. The sprite is centred on it.
        var footprint: NSSize
        /// Subagent mascots render at this fraction of a session mascot's size.
        var subagentScale: CGFloat = 0.75
        /// Points per tick. Slightly different speeds keep several mascots
        /// from marching in lockstep.
        var speeds: ClosedRange<CGFloat>
        var tickInterval: TimeInterval = 0.03
        /// States in which a mascot stands still instead of walking.
        var restingStates: Set<ClawdState> = []
        /// Tick interval while every mascot rests, to save energy. nil keeps
        /// `tickInterval`.
        var restingTickInterval: TimeInterval?
        /// Nearest-neighbour scaling and frames on the pixel grid, for pixel
        /// art blown up on a desktop.
        var crisp = false
    }

    /// Shows an outfit over the sprite. Its layer's contents belong to
    /// SpriteAnimator, so AppKit is told it draws nothing; clicks go to the
    /// stage, as they do for the sprite.
    final class OutfitView: NSView {
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {}
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    final class Mascot {
        /// What the stage moves, fades and hit-tests: the sprite (tinted) with
        /// its outfit (never tinted) on top, both filling it.
        let view = NSView()
        let imageView: NSImageView
        let outfitView: OutfitView
        let animator: SpriteAnimator
        /// The tool behind the current sprite, to pick it again when re-dressing.
        var tool: String?
        let size: NSSize
        var x: CGFloat
        var direction: CGFloat
        let speed: CGFloat
        var lane: Int
        var state: ClawdState = .idle
        /// Height of the box's bottom above the ground: 0 unless thrown.
        var y: CGFloat = 0
        /// What the Clawd is doing besides showing its session's state.
        var activity: Activity = .none
        /// No high-fives before this time (`MascotTroupe.clock`).
        var nextPlay: TimeInterval = 0
        /// The compaction squeeze is running.
        var compacting = false
        /// Standing still but stepping away from a neighbour on top of it.
        var crowded = false
        /// No trick before this time (`MascotTroupe.clock`).
        var nextTrick: TimeInterval = 0
        /// No kicking the ball again before this time.
        var nextKick: TimeInterval = 0
        /// Zoomies until this time; 0 when not running.
        var boostUntil: TimeInterval = 0
        /// Steps per second of the bounce on its layer now, at pace 1; nil
        /// when it isn't bouncing.
        var gaitPace: CGFloat?

        enum Activity: Equatable {
            case none
            /// Stopped, jumping with a neighbour, until this time.
            case highFive(until: TimeInterval)
            /// Being dragged around the desktop.
            case held
            /// Thrown, with this velocity in points per second.
            case flying(vx: CGFloat, vy: CGFloat)
            /// On a skateboard until this time, rolling along fast.
            case riding(until: TimeInterval)
            /// Stopped for a dance until this time.
            case dancing(until: TimeInterval)
            /// Stopped, celebrating a goal, until this time.
            case celebrating(until: TimeInterval)
        }

        var isAirborne: Bool {
            switch activity {
            case .held, .flying: return true
            case .none, .highFive, .riding, .dancing, .celebrating: return false
            }
        }

        init(size: NSSize, x: CGFloat, direction: CGFloat, speed: CGFloat, lane: Int,
             outfit: @escaping () -> Outfit? = { Outfit.current() }, spriteBundle: Bundle = .main) {
            let imageView = NSImageView(), outfitView = OutfitView()
            self.imageView = imageView
            self.outfitView = outfitView
            animator = SpriteAnimator(imageView: imageView, overlayView: outfitView,
                                      outfit: outfit, bundle: spriteBundle)
            self.size = size
            self.x = x
            self.direction = direction
            self.speed = speed
            self.lane = lane
            view.wantsLayer = true
            for subview in [imageView, outfitView] as [NSView] {
                subview.frame = view.bounds
                subview.autoresizingMask = [.width, .height]
                view.addSubview(subview)
            }
        }
    }

    let view: NSView
    let metrics: Metrics
    private(set) var mascots: [String: Mascot] = [:]
    /// Called after every tick, once mascots have moved.
    var onTick: (() -> Void)?
    private var timer: Timer?
    private var running = false
    private var outfitObserver: NSObjectProtocol?
    /// What the Clawd with this id wears; asked on every sprite change.
    private let outfit: (String) -> Outfit?
    /// Where the sprites come from (tests point it at the repo).
    private let spriteBundle: Bundle
    /// Whether Clawds high-five when they meet, and do tricks; asked every tick.
    private let playful: () -> Bool
    /// Which trick a Clawd does next (tests pick their own).
    private let pickTrick: () -> MascotPlay.Trick
    /// Seconds, for high-five timing (tests drive their own).
    private let clock: () -> TimeInterval

    /// Walkable x ranges in `view`. Mascots are spread over them and stay in
    /// theirs; changing the lanes moves anyone left outside.
    var lanes: [ClosedRange<CGFloat>] {
        didSet {
            guard lanes != oldValue else { return }
            // A lane somewhere else entirely (the other side of the Dock)
            // counts as new, though there are as many as before.
            let moved = zip(lanes, oldValue).contains { !$0.overlaps($1) }
            relane(redistribute: lanes.count != oldValue.count || moved)
        }
    }

    /// `outfit`, `spriteBundle`, `playful` and `clock` are for tests; the app
    /// uses the defaults.
    init(view: NSView, metrics: Metrics, lanes: [ClosedRange<CGFloat>],
         outfit: @escaping (String) -> Outfit? = { Outfit.current(for: $0) }, spriteBundle: Bundle = .main,
         playful: @escaping () -> Bool = { Preferences.playfulClawds },
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         pickTrick: @escaping () -> MascotPlay.Trick = { MascotPlay.Trick.allCases.randomElement() ?? .spin }) {
        self.view = view
        self.pickTrick = pickTrick
        self.outfit = outfit
        self.spriteBundle = spriteBundle
        self.playful = playful
        self.clock = clock
        self.metrics = metrics
        self.lanes = lanes
        outfitObserver = NotificationCenter.default.addObserver(
            forName: Outfit.didChange, object: nil, queue: .main
        ) { [weak self] _ in self?.redress() }
    }

    deinit {
        outfitObserver.map(NotificationCenter.default.removeObserver)
    }

    // MARK: - Mascots

    /// Adds a mascot unless one with this id is already here. Returns whether it did.
    @discardableResult
    func add(id: String, colorSlot: Int, isSubagent: Bool) -> Bool {
        guard mascots[id] == nil, !lanes.isEmpty else { return false }
        let scale = isSubagent ? metrics.subagentScale : 1
        let size = NSSize(width: metrics.footprint.width * scale, height: metrics.footprint.height * scale)
        let lane = MascotWalk.pickLane(lanes: lanes, counts: laneCounts()) ?? 0
        let range = MascotWalk.bounds(width: size.width, lane: lanes[lane])
        let neighbours = mascots.values.filter { $0.lane == lane && !$0.isAirborne }
            .map { $0.x + $0.size.width / 2 - size.width / 2 }
        let mascot = Mascot(
            size: size,
            x: MascotWalk.roomiestSpot(in: range, others: neighbours) ?? CGFloat.random(in: range),
            direction: Bool.random() ? 1 : -1,
            speed: CGFloat.random(in: metrics.speeds),
            lane: lane,
            outfit: { [outfit] in outfit(id) },
            spriteBundle: spriteBundle
        )
        let color = ClawdColor.forSlot(colorSlot)
        if !color.isOriginal {
            mascot.imageView.layerUsesCoreImageFilters = true
            mascot.imageView.contentFilters = color.filters()
        }
        mascot.nextTrick = clock() + TimeInterval.random(in: 8...25)
        mascot.animator.set(state: .idle, animated: false)
        layout(mascot)
        updateGait(mascot)
        mascot.view.alphaValue = 0
        view.addSubview(mascot.view)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            mascot.view.animator().alphaValue = 1
        }
        mascots[id] = mascot
        updateTimer()
        return true
    }

    /// Fades a mascot out. Returns whether there was one.
    @discardableResult
    func remove(id: String) -> Bool {
        guard let mascot = mascots.removeValue(forKey: id) else { return false }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            mascot.view.animator().alphaValue = 0
        }, completionHandler: {
            mascot.view.removeFromSuperview()
        })
        updateTimer()
        return true
    }

    /// Drops every mascot at once, with no fade.
    func removeAll() {
        for mascot in mascots.values { mascot.view.removeFromSuperview() }
        mascots.removeAll()
        game?.view.removeFromSuperview()
        game = nil
        updateTimer()
    }

    /// `tool` is the Claude Code tool name from PreToolUse; the animator uses
    /// it to pick a tool-specific sprite.
    ///
    /// A new state ends a high-five (the session needs showing). A Clawd in
    /// the air keeps flailing and shows it on landing.
    func set(state: ClawdState, tool: String?, id: String) {
        guard let mascot = mascots[id] else { return }
        mascot.state = state
        mascot.tool = tool
        endPlay(mascot)
        if !mascot.isAirborne { showSprite(mascot) }
        updateTimer()
    }

    func setAll(state: ClawdState) {
        for mascot in mascots.values {
            mascot.state = state
            mascot.tool = nil
            endPlay(mascot)
            if !mascot.isAirborne { showSprite(mascot) }
        }
        updateTimer()
    }

    /// A new state ends whatever game the Clawd was playing (the session
    /// needs showing); being in the air carries on.
    private func endPlay(_ mascot: Mascot) {
        switch mascot.activity {
        case .highFive, .riding, .dancing, .celebrating: mascot.activity = .none
        case .none, .held, .flying: break
        }
    }

    /// Walking along: free, or on a skateboard.
    private func strolls(_ mascot: Mascot) -> Bool {
        switch mascot.activity {
        case .none, .riding: return !standsStill(mascot)
        case .highFive, .dancing, .celebrating, .held, .flying: return false
        }
    }

    /// Shows every mascot's sprite again, in whatever Clawd wears now.
    func redress() {
        for mascot in mascots.values { showSprite(mascot) }
    }

    /// The sprite for what the mascot is doing: flailing in the air, jumping
    /// in a high-five, else its session's state. Then the size it needs
    /// (resting mascots don't move, but a new sprite may be another size)
    /// and the compaction squeeze.
    private func showSprite(_ mascot: Mascot) {
        switch mascot.activity {
        case .held, .flying: mascot.animator.set(state: .waking, tool: nil)
        case .highFive: mascot.animator.set(state: .happy, tool: nil, inUse: spritesInUse(besides: mascot))
        case .riding: mascot.animator.set(sprite: MascotPlay.skateSprite)
        case .dancing: mascot.animator.set(sprite: MascotPlay.danceSprite)
        case .celebrating: mascot.animator.set(sprite: MascotPlay.celebrationSprite)
        case .none:
            mascot.animator.set(state: mascot.state, tool: mascot.tool, walking: walksOnFeet(mascot),
                                inUse: spritesInUse(besides: mascot))
        }
        layout(mascot)
        updateSqueeze(mascot)
        updateGait(mascot)
    }

    /// How many other Clawds show each sprite now, so a Clawd changing
    /// sprite picks one nobody else is showing (`SpriteAnimator.set`).
    private func spritesInUse(besides mascot: Mascot) -> [String: Int] {
        var counts: [String: Int] = [:]
        for other in mascots.values where other !== mascot {
            if let path = other.animator.currentSpritePath { counts[path, default: 0] += 1 }
        }
        return counts
    }

    /// Strolling on his own two (four) feet: free, not standing still, and
    /// not in a sprite that already walks (the sleepwalker).
    private func walksOnFeet(_ mascot: Mascot) -> Bool {
        mascot.activity == .none && !standsStill(mascot) && !MascotPlay.ownGaitStates.contains(mascot.state)
    }

    /// Points per tick for a walking mascot: its own speed, at its state's
    /// pace, faster during zoomies.
    private func walkingSpeed(_ mascot: Mascot, now: TimeInterval) -> CGFloat {
        var boost: CGFloat = now < mascot.boostUntil ? MascotPlay.zoomiesBoost : 1
        if case .riding = mascot.activity { boost = MascotPlay.skateBoost }
        return mascot.speed * MascotPlay.pace(for: mascot.state) * boost
    }

    /// The step bounce (`MascotPlay.gait`) while a Clawd walks, in time with
    /// how fast he goes; none while he stands still, plays, is in the air, or
    /// in a sprite that walks on its own.
    private func updateGait(_ mascot: Mascot) {
        guard let layer = mascot.view.layer else { return }
        // Feet that step are the gait; the bounce is for sprites whose feet
        // don't show, so they still look like they're walking.
        let bounces = walksOnFeet(mascot) && !mascot.animator.currentLegsWalk
        let middle = (metrics.speeds.lowerBound + metrics.speeds.upperBound) / 2
        let pace: CGFloat? = bounces ? walkingSpeed(mascot, now: clock()) / max(middle, 0.001) : nil
        guard pace != mascot.gaitPace else { return }
        mascot.gaitPace = pace
        layer.removeAnimation(forKey: MascotPlay.gaitKey)
        guard let pace else { return }
        let scale = mascot.size.height / metrics.footprint.height
        layer.add(MascotPlay.gait(lift: MascotPlay.stepLiftPixels * metrics.pointsPerSpritePixel * scale, pace: pace),
                  forKey: MascotPlay.gaitKey)
    }

    /// Compaction (PreCompact) squeezes Clawd like an accordion until it's
    /// over, then he springs back up.
    private func updateSqueeze(_ mascot: Mascot) {
        let compacting = mascot.activity == .none
            && mascot.state == .working && mascot.tool == StateMachine.compactTool
        guard compacting != mascot.compacting, let layer = mascot.view.layer else { return }
        mascot.compacting = compacting
        if compacting {
            layer.add(MascotPlay.squeeze(for: layer), forKey: MascotPlay.squeezeKey)
        } else {
            layer.removeAnimation(forKey: MascotPlay.squeezeKey)
            if mascot.activity == .none {
                layer.add(MascotPlay.pop(for: layer), forKey: MascotPlay.springKey)
            }
        }
    }

    // MARK: - Walking

    /// Starts moving mascots. Combined with each GIF's own frame animation
    /// (SpriteAnimator plays it with Core Animation), it gives the impression of Clawd strolling
    /// left and right. Pattern adapted from avatsaev/touchbar_nyancat.
    func start() {
        running = true
        updateTimer()
    }

    func stop() {
        running = false
        updateTimer()
    }

    /// In a state that doesn't walk (asleep, on the desktop).
    private func standsStill(_ mascot: Mascot) -> Bool {
        mascot.activity == .none && metrics.restingStates.contains(mascot.state)
    }

    /// Standing still in its lane, with room around it: nothing to move it
    /// until the state changes.
    private func isResting(_ mascot: Mascot) -> Bool {
        standsStill(mascot) && isHome(mascot) && !mascot.crowded
    }

    /// Inside its lane (a thrown Clawd may land outside and walk back).
    private func isHome(_ mascot: Mascot) -> Bool {
        guard lanes.indices.contains(mascot.lane) else { return true }
        return MascotWalk.bounds(width: mascot.size.width, lane: lanes[mascot.lane]).contains(mascot.x)
    }

    /// Runs the timer at walking speed while anyone walks, slower (if
    /// configured) while everyone rests, and not at all when stopped.
    private func updateTimer() {
        let interval: TimeInterval? = if !running {
            nil
        } else if let slow = metrics.restingTickInterval, mascots.values.allSatisfy(isResting) {
            slow
        } else {
            metrics.tickInterval
        }
        if timer?.timeInterval == interval, timer?.isValid == true { return }
        timer?.invalidate()
        timer = nil
        guard let interval else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = interval * 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Exposed for tests: one step for every walking mascot, a physics step
    /// for thrown ones, and high-fives for any that meet.
    func tick() {
        let now = clock()
        var counts = laneCounts()
        for mascot in mascots.values {
            switch mascot.activity {
            case .held:
                continue
            case .flying(let vx, let vy):
                fly(mascot, vx: vx, vy: vy)
                continue
            case .highFive(let until), .dancing(let until), .celebrating(let until):
                guard now >= until else { continue }
                mascot.activity = .none
                showSprite(mascot)
            case .riding(let until):
                if now >= until {
                    mascot.activity = .none
                    showSprite(mascot)
                }
            case .none:
                break
            }
            guard lanes.indices.contains(mascot.lane) else { continue }
            if !isHome(mascot) {
                walkHome(mascot)
                continue
            }
            if standsStill(mascot) { continue }
            if mascot.boostUntil > 0, now >= mascot.boostUntil {
                mascot.boostUntil = 0
                updateGait(mascot)
            }
            let heading = mascot.direction
            (mascot.x, mascot.direction) = MascotWalk.step(
                x: mascot.x, direction: heading, speed: walkingSpeed(mascot, now: now),
                width: mascot.size.width, lane: lanes[mascot.lane])
            // Turned at a lane end next to another lane: maybe carry on there.
            if lanes.count > 1, mascot.direction != heading,
               let target = MascotWalk.hop(from: mascot.lane, upper: heading > 0, counts: counts) {
                counts[mascot.lane] -= 1
                counts[target] += 1
                mascot.lane = target
                let range = MascotWalk.bounds(width: mascot.size.width, lane: lanes[target])
                mascot.x = heading > 0 ? range.lowerBound : range.upperBound
                mascot.direction = heading
            }
            layout(mascot)
        }
        if playful() {
            startHighFives(now: now)
            startTricks(now: now)
            playFootball(now: now)
        } else if game != nil {
            endGame()
        }
        keepApart()
        onTick?()
    }

    // MARK: - Personal space

    /// Clawds sharing a lane keep out of each other's way (see
    /// `MascotWalk.keepApart`). Runs after high-fives, so two Clawds free to
    /// play still meet; everyone else turns back or steps aside.
    private func keepApart() {
        var anyCrowdingChanged = false
        for (lane, group) in Dictionary(grouping: mascots.values, by: \.lane) where lanes.indices.contains(lane) {
            let present = group.filter { !$0.isAirborne && isHome($0) }
            var bodies = present.map { mascot in
                MascotWalk.Body(
                    x: mascot.x, width: mascot.size.width, direction: mascot.direction,
                    reach: walker(mascot).reach,
                    walks: strolls(mascot),
                    standsStill: standsStill(mascot),
                    bounds: MascotWalk.bounds(width: mascot.size.width, lane: lanes[lane]))
            }
            let stepped = MascotWalk.keepApart(&bodies, push: metrics.speeds.lowerBound)
            for (i, mascot) in present.enumerated() {
                mascot.direction = bodies[i].direction
                let crowded = stepped.contains(i)
                if crowded != mascot.crowded { mascot.crowded = crowded; anyCrowdingChanged = true }
                if bodies[i].x != mascot.x {
                    mascot.x = bodies[i].x
                    layout(mascot)
                }
            }
        }
        if anyCrowdingChanged { updateTimer() }
    }

    /// Back to its lane, a little faster than strolling, after landing
    /// outside it (on the Dock, say).
    private func walkHome(_ mascot: Mascot) {
        let range = MascotWalk.bounds(width: mascot.size.width, lane: lanes[mascot.lane])
        let heading: CGFloat = mascot.x < range.lowerBound ? 1 : -1
        let next = mascot.x + mascot.speed * 1.5 * heading
        mascot.direction = heading
        mascot.x = heading > 0 ? min(next, range.lowerBound) : max(next, range.upperBound)
        layout(mascot)
    }

    // MARK: - High-fives

    /// Neighbours in a lane walking into each other, both free to play, stop
    /// and high-five, then walk off the way they came.
    private func startHighFives(now: TimeInterval) {
        let free = mascots.values.filter { mascot in
            mascot.activity == .none && MascotPlay.socialStates.contains(mascot.state)
                && !isResting(mascot) && isHome(mascot) && now >= mascot.nextPlay
        }
        for (_, group) in Dictionary(grouping: free, by: \.lane) where group.count > 1 {
            let sorted = group.sorted { $0.x < $1.x }
            var i = 0
            while i + 1 < sorted.count {
                let (a, b) = (sorted[i], sorted[i + 1])
                if MascotPlay.meets(walker(a), walker(b)) {
                    for (mascot, away) in [(a, CGFloat(-1)), (b, 1)] {
                        mascot.activity = .highFive(until: now + MascotPlay.highFiveDuration)
                        mascot.nextPlay = now + MascotPlay.highFiveDuration + MascotPlay.highFiveCooldown
                        mascot.direction = away
                        showSprite(mascot)
                    }
                    i += 2
                } else {
                    i += 1
                }
            }
        }
    }

    // MARK: - Tricks

    /// Free Clawds whose turn has come show off (see `MascotPlay.Trick`).
    private func startTricks(now: TimeInterval) {
        for mascot in mascots.values
        where mascot.activity == .none && MascotPlay.trickStates.contains(mascot.state)
            && isHome(mascot) && now >= mascot.nextTrick {
            mascot.nextTrick = now + TimeInterval.random(in: MascotPlay.trickInterval)
            perform(pickTrick(), mascot, now: now)
        }
    }

    /// Exposed for tests.
    func perform(_ trick: MascotPlay.Trick, _ mascot: Mascot, now: TimeInterval) {
        guard let layer = mascot.view.layer else { return }
        switch trick {
        case .spin:
            layer.add(MascotPlay.spin(for: layer), forKey: MascotPlay.trickKey)
        case .jump:
            let scale = mascot.size.height / metrics.footprint.height
            layer.add(MascotPlay.jump(for: layer, height: 10 * metrics.pointsPerSpritePixel * scale),
                      forKey: MascotPlay.trickKey)
        case .zoomies:
            mascot.boostUntil = now + MascotPlay.zoomiesDuration
            updateGait(mascot)
        case .skateboard:
            // One skateboard, one dance floor: someone else is on it, so
            // show off another way.
            guard !mascots.values.contains(where: { if case .riding = $0.activity { return true }; return false }) else {
                return perform(.spin, mascot, now: now)
            }
            mascot.activity = .riding(until: now + MascotPlay.skateDuration)
            showSprite(mascot)
        case .dance:
            guard !mascots.values.contains(where: { if case .dancing = $0.activity { return true }; return false }) else {
                return perform(.jump, mascot, now: now)
            }
            mascot.activity = .dancing(until: now + MascotPlay.danceDuration)
            showSprite(mascot)
        case .soccer:
            if !startGame(by: mascot, now: now) { perform(.dance, mascot, now: now) }
        }
    }

    // MARK: - Football

    /// A ball on the stage and the game around it.
    final class Game {
        let view = NSView()
        let art = CALayer()
        var ball: MascotPlay.Ball
        var lane: Int
        let until: TimeInterval
        /// Who touched it last, to celebrate if it goes in.
        var lastKicker: String?
        /// Signed distance rolled, which turns the art.
        var rolled: CGFloat = 0

        init(ball: MascotPlay.Ball, lane: Int, until: TimeInterval) {
            self.ball = ball
            self.lane = lane
            self.until = until
        }
    }

    /// The game being played, if any. One at a time, in one lane.
    private(set) var game: Game?

    private var ballDiameter: CGFloat { MascotPlay.ballPixels * metrics.pointsPerSpritePixel }

    /// Where the ball's centre may be in `lane`.
    private func ballRange(_ lane: ClosedRange<CGFloat>) -> ClosedRange<CGFloat> {
        let r = ballDiameter / 2
        let low = lane.lowerBound + r, high = lane.upperBound - r
        return low <= high ? low...high : (lane.lowerBound + lane.upperBound) / 2...(lane.lowerBound + lane.upperBound) / 2
    }

    /// Puts a ball down just in front of `mascot`. Returns false when a game
    /// is already on.
    @discardableResult
    func startGame(by mascot: Mascot, now: TimeInterval) -> Bool {
        guard game == nil, lanes.indices.contains(mascot.lane) else { return false }
        let range = ballRange(lanes[mascot.lane])
        let ahead = mascot.x + mascot.size.width / 2 + mascot.direction * (mascot.size.width / 2 + ballDiameter)
        let game = Game(ball: MascotPlay.Ball(x: min(max(ahead, range.lowerBound), range.upperBound)),
                        lane: mascot.lane, until: now + MascotPlay.gameDuration)
        game.view.wantsLayer = true
        game.art.contents = MascotPlay.ballImage()
        game.art.magnificationFilter = .nearest
        game.view.layer?.addSublayer(game.art)
        game.view.alphaValue = 0
        view.addSubview(game.view, positioned: .below, relativeTo: nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            game.view.animator().alphaValue = 1
        }
        self.game = game
        layoutBall()
        return true
    }

    /// One tick of the game: the ball rolls, every free Clawd in its lane runs
    /// after it and kicks it when he gets there, and a goal makes the last
    /// kicker celebrate. Busy Clawds walk on as usual.
    private func playFootball(now: TimeInterval) {
        guard let game else { return }
        guard lanes.indices.contains(game.lane), now < game.until else { endGame(); return }
        let scale = metrics.pointsPerSpritePixel
        let before = game.ball.x
        let (ball, goal) = MascotPlay.roll(game.ball, range: ballRange(lanes[game.lane]), scale: scale)
        game.ball = ball
        game.rolled += ball.x - before
        if goal, let id = game.lastKicker, let scorer = mascots[id], scorer.activity == .none {
            scorer.activity = .celebrating(until: now + MascotPlay.celebrationDuration)
            showSprite(scorer)
            game.lastKicker = nil
        }
        for (id, mascot) in mascots
        where mascot.lane == game.lane && mascot.activity == .none
            && MascotPlay.trickStates.contains(mascot.state) && isHome(mascot) {
            let offset = game.ball.x - (mascot.x + mascot.size.width / 2)
            if abs(offset) > mascot.size.width * 0.1 { mascot.direction = offset > 0 ? 1 : -1 }
            guard abs(offset) <= (mascot.size.width + ballDiameter) / 2, game.ball.y < ballDiameter,
                  now >= mascot.nextKick else { continue }
            game.ball = MascotPlay.kick(game.ball, direction: offset == 0 ? mascot.direction : offset,
                                        power: .random(in: 0...1), scale: scale)
            game.lastKicker = id
            mascot.nextKick = now + MascotPlay.kickCooldown
            if let layer = mascot.view.layer {
                let size = mascot.size.height / metrics.footprint.height
                layer.add(MascotPlay.jump(for: layer, height: 4 * scale * size), forKey: MascotPlay.trickKey)
            }
        }
        layoutBall()
    }

    /// The ball on the ground (or in the air), turned a quarter at a time as
    /// it rolls, so the pixel art stays crisp.
    private func layoutBall() {
        guard let game else { return }
        let d = ballDiameter
        var frame = NSRect(x: game.ball.x - d / 2, y: game.ball.y, width: d, height: d)
        if metrics.crisp, view.window != nil {
            frame = view.backingAlignedRect(frame, options: .alignAllEdgesNearest)
        }
        game.view.frame = frame
        let quarters = (game.rolled / (CGFloat.pi * d / 4)).rounded(.down)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // bounds and position, not frame: the layer is rotated.
        game.art.bounds = CGRect(origin: .zero, size: frame.size)
        game.art.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        game.art.setAffineTransform(CGAffineTransform(rotationAngle: -quarters * .pi / 2))
        CATransaction.commit()
    }

    /// Full time: the ball fades away.
    func endGame() {
        guard let game else { return }
        self.game = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.4
            game.view.animator().alphaValue = 0
        }, completionHandler: {
            game.view.removeFromSuperview()
        })
    }

    private func walker(_ mascot: Mascot) -> MascotPlay.Walker {
        let scale = mascot.size.height / metrics.footprint.height
        return MascotPlay.Walker(centerX: mascot.x + mascot.size.width / 2, direction: mascot.direction,
                                 reach: MascotPlay.reachPixels / 2 * metrics.pointsPerSpritePixel * scale)
    }

    // MARK: - Throwing

    /// Picks a Clawd up: it flails and stops walking until `release`. Also
    /// catches one in mid-air. Returns whether there was one.
    @discardableResult
    func beginHold(id: String) -> Bool {
        guard let mascot = mascots[id] else { return false }
        let wasAirborne = mascot.isAirborne
        mascot.activity = .held
        mascot.view.layer?.removeAnimation(forKey: MascotPlay.springKey)
        if !wasAirborne { showSprite(mascot) }
        updateTimer()
        return true
    }

    /// Moves a held Clawd's box (bottom-left corner) to `origin`, kept on stage.
    func moveHeld(id: String, to origin: NSPoint) {
        guard let mascot = mascots[id], mascot.activity == .held else { return }
        mascot.x = min(max(origin.x, 0), max(0, view.bounds.width - mascot.size.width))
        mascot.y = max(0, origin.y)
        layout(mascot)
    }

    /// Lets go of a held Clawd with `velocity` (points per second). It falls,
    /// bounces, and walks back to its lane once it lands.
    func release(id: String, velocity: CGVector) {
        guard let mascot = mascots[id], mascot.activity == .held else { return }
        mascot.activity = .flying(vx: velocity.dx, vy: velocity.dy)
        updateTimer()
    }

    /// Some Clawd is held or flying.
    var hasAirborne: Bool { mascots.values.contains(where: \.isAirborne) }

    private func fly(_ mascot: Mascot, vx: CGFloat, vy: CGFloat) {
        let (flight, landed) = MascotPlay.fly(
            MascotPlay.Flight(x: mascot.x, y: mascot.y, vx: vx, vy: vy),
            dt: CGFloat(metrics.tickInterval),
            xRange: 0...max(0, view.bounds.width - mascot.size.width),
            maxY: max(0, view.bounds.height - mascot.view.frame.height))
        mascot.x = flight.x
        mascot.y = flight.y
        guard landed else {
            mascot.activity = .flying(vx: flight.vx, vy: flight.vy)
            layout(mascot)
            return
        }
        // Down: join the lane it landed in (or the nearest), squash, carry on.
        mascot.activity = .none
        mascot.y = 0
        if let lane = MascotPlay.landingLane(x: mascot.x, width: mascot.size.width, lanes: lanes) {
            mascot.lane = lane
        }
        showSprite(mascot)
        if let layer = mascot.view.layer {
            layer.add(MascotPlay.landing(for: layer), forKey: MascotPlay.springKey)
        }
        updateTimer()
    }

    private func laneCounts() -> [Int] {
        var counts = Array(repeating: 0, count: lanes.count)
        for mascot in mascots.values where counts.indices.contains(mascot.lane) { counts[mascot.lane] += 1 }
        return counts
    }

    /// After the lanes change, pull every mascot back inside its lane. When the
    /// number of lanes changed, or one is in a new place, deal everyone out
    /// again so they spread over all of them; otherwise (the Dock's ends moved
    /// a little) each keeps its lane unless it's gone.
    private func relane(redistribute: Bool) {
        guard !lanes.isEmpty else { return }
        if redistribute {
            let all = Array(mascots.values)
            for (mascot, lane) in zip(all, MascotWalk.distribute(xs: all.map(\.x), lanes: lanes)) {
                mascot.lane = lane
            }
        }
        for mascot in mascots.values {
            if !lanes.indices.contains(mascot.lane) {
                mascot.lane = MascotWalk.pickLane(lanes: lanes, counts: laneCounts()) ?? 0
            }
            let range = MascotWalk.bounds(width: mascot.size.width, lane: lanes[mascot.lane])
            if redistribute && !range.contains(mascot.x) {
                // Dealt to another lane: a random spot, not a pile-up at its end.
                mascot.x = CGFloat.random(in: range)
            } else {
                mascot.x = min(max(mascot.x, range.lowerBound), range.upperBound)
            }
            layout(mascot)
        }
    }

    /// Sprite at fixed scale, standing on the ground (y = 0), centred on the
    /// mascot's walking box and kept in its lane. The image view matches the
    /// GIF's aspect exactly, so there is no letterbox padding to compensate for.
    /// A Clawd in the air or walking home is kept on stage, not in its lane.
    private func layout(_ mascot: Mascot) {
        guard lanes.indices.contains(mascot.lane) else { return }
        let scale = mascot.size.height / metrics.footprint.height   // 1, or subagentScale
        let pixels = mascot.animator.currentSpriteSize
        let sprite = NSSize(width: pixels.width * metrics.pointsPerSpritePixel * scale,
                            height: pixels.height * metrics.pointsPerSpritePixel * scale)
        let stage = 0...max(0, view.bounds.width)
        let lane = mascot.isAirborne || !isHome(mascot) ? stage : lanes[mascot.lane]
        var frame = MascotWalk.spriteFrame(boxX: mascot.x, boxWidth: mascot.size.width,
                                           spriteSize: sprite, lane: lane,
                                           stage: stage, groundY: mascot.y)
        if metrics.crisp {
            if view.window != nil {
                frame = view.backingAlignedRect(frame, options: .alignAllEdgesNearest)
            }
            mascot.view.layer.map(Self.useNearestFilter)
        }
        mascot.view.frame = frame
    }

    /// SpriteAnimator plays frames on the image view's own layer; the walk
    /// also covers any sublayers AppKit adds, checked each layout. Setting a
    /// filter only when different keeps ticks cheap.
    ///
    /// Enlarging uses nearest-neighbour so pixels stay square. Shrinking (the
    /// smaller desktop sizes, below one device pixel per sprite pixel) uses
    /// linear filtering: nearest would drop whole rows and columns of pixels.
    private static func useNearestFilter(_ layer: CALayer) {
        if layer.magnificationFilter != .nearest { layer.magnificationFilter = .nearest }
        if layer.minificationFilter != .linear { layer.minificationFilter = .linear }
        for sublayer in layer.sublayers ?? [] { useNearestFilter(sublayer) }
    }

    // MARK: - Hit-testing

    /// The mascot under `x`, judged by sprite frames widened by `slop`
    /// (Touch Bar taps: mascots are small and moving).
    func mascot(atX x: CGFloat, slop: CGFloat) -> String? {
        MascotWalk.hit(x: x, frames: mascots.mapValues { $0.view.frame }, slop: slop)
    }

    /// The mascot whose walking box (on the ground, or wherever it was
    /// thrown) contains `point`.
    func mascot(at point: NSPoint) -> String? {
        MascotWalk.hit(point: point, boxes: hitBoxes())
    }

    func hitBoxes() -> [String: NSRect] {
        mascots.mapValues { NSRect(x: $0.x, y: $0.y, width: $0.size.width, height: $0.size.height) }
    }

    /// Quick dip in opacity so the tap visibly registered.
    func flash(id: String) {
        guard let mascot = mascots[id] else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            mascot.view.animator().alphaValue = 0.35
        }, completionHandler: {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                mascot.view.animator().alphaValue = 1
            }
        })
    }
}
