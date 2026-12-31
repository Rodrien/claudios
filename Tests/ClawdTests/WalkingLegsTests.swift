#if canImport(XCTest)
import XCTest
@testable import Clawd

final class WalkingLegsTests: XCTestCase {

    /// A Clawd drawn on a grid: torso rows of 70 px, then four 7 px legs
    /// 20 px tall, `#` for body.
    private func clawd() -> (width: Int, height: Int, body: Set<[Int]>) {
        var body = Set<[Int]>()
        for y in 0..<40 { for x in 5..<75 { body.insert([x, y]) } }
        for leg in [10, 25, 45, 60] { for y in 40..<60 { for x in leg..<(leg + 7) { body.insert([x, y]) } } }
        return (80, 62, body)
    }

    func testStance_findsFourLegsStandingOnTheGround() throws {
        let c = clawd()
        let stance = try XCTUnwrap(WalkingLegs.stance(width: c.width, height: c.height) { c.body.contains([$0, $1]) })
        XCTAssertEqual(stance.ground, 59)
        XCTAssertEqual(stance.legRows, 20)
        XCTAssertEqual(stance.legs.map(\.minX), [10, 25, 45, 60])
        XCTAssertEqual(stance.lifted(phase: 0).map(\.minX), [10, 45], "outer left and inner right")
        XCTAssertEqual(stance.lifted(phase: 1).map(\.minX), [25, 60])
    }

    func testStance_noneWhenLyingDownOrLegsTooShort() {
        // Flat on the ground: the bottom row is one wide run.
        var flat = Set<[Int]>()
        for y in 30..<40 { for x in 0..<80 { flat.insert([x, y]) } }
        XCTAssertNil(WalkingLegs.stance(width: 80, height: 40) { flat.contains([$0, $1]) })
        // Stubs two pixels tall.
        var stubs = Set<[Int]>()
        for y in 0..<20 { for x in 0..<80 { stubs.insert([x, y]) } }
        for leg in [10, 50] { for y in 20..<22 { for x in leg..<(leg + 7) { stubs.insert([x, y]) } } }
        XCTAssertNil(WalkingLegs.stance(width: 80, height: 22) { stubs.contains([$0, $1]) })
        XCTAssertNil(WalkingLegs.stance(width: 10, height: 10) { _, _ in false })
    }

    func testLift_clearsTheFeetOfOnePairOnly() throws {
        let c = clawd()
        let bytesPerRow = c.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * c.height)
        for p in c.body { let i = p[1] * bytesPerRow + p[0] * 4; pixels[i + 3] = 255; pixels[i] = 1 }
        func isBody(_ x: Int, _ y: Int) -> Bool { pixels[y * bytesPerRow + x * 4] == 1 && pixels[y * bytesPerRow + x * 4 + 3] == 255 }
        let stance = try XCTUnwrap(WalkingLegs.stance(width: c.width, height: c.height, isBody: isBody))
        pixels.withUnsafeMutableBufferPointer { buffer in
            let base = buffer.baseAddress!
            WalkingLegs.lift(stance, phase: 0, pixels: base, width: c.width, height: c.height,
                             bytesPerRow: bytesPerRow) { x, y in
                base[y * bytesPerRow + x * 4] == 1 && base[y * bytesPerRow + x * 4 + 3] == 255
            }
        }
        XCTAssertFalse(isBody(12, 59), "lifted foot")
        XCTAssertFalse(isBody(12, 59 - WalkingLegs.liftRows + 1))
        XCTAssertTrue(isBody(12, 59 - WalkingLegs.liftRows), "the rest of the leg stays")
        XCTAssertTrue(isBody(27, 59), "the other pair stands")
        XCTAssertTrue(isBody(40, 10), "the body is untouched")
    }

    func testTimeline_wholeEvenNumberOfSteps_sameLength_noSlivers() {
        let delays = Array(repeating: 1.0 / 15, count: 45) + [1.0]
        let segments = WalkingLegs.timeline(delays: delays)
        XCTAssertEqual(segments.map(\.delay).reduce(0, +), delays.reduce(0, +), accuracy: 1e-9)
        XCTAssertEqual(segments.first?.phase, 0)
        XCTAssertEqual(segments.last?.phase, 1, "ends on the other foot, so the loop alternates")
        XCTAssertTrue(segments.allSatisfy { $0.delay >= 0.02 })
        XCTAssertGreaterThan(segments.filter { $0.frame == 45 }.count, 2, "a long hold keeps stepping")
        XCTAssertEqual(Set(segments.map(\.frame)), Set(delays.indices))
    }

    // MARK: - On the real sprites

    private func sprite(_ path: String) throws -> URL {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/sprites/\(path)")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("sprites not found") }
        return url
    }

    func testDecode_walkingSpritesStepWithTheirFeet_othersStayAsTheyAre() throws {
        for path in ["working/clawd-typing.gif", "idle/clawd-bubble.gif", "idle/clawd-juggling.gif",
                     "notification/clawd-notification.gif", "thinking/clawd-thinking.gif"] {
            let plain = try XCTUnwrap(SpriteFrames.decode(url: try sprite(path)))
            let walking = try XCTUnwrap(SpriteFrames.decode(url: try sprite(path), walking: true))
            XCTAssertTrue(walking.legsWalk, path)
            XCTAssertFalse(plain.legsWalk, path)
            XCTAssertEqual(walking.duration, plain.duration, accuracy: 0.001, path)
            XCTAssertGreaterThanOrEqual(walking.frames.count, plain.frames.count, path)
        }
        for path in ["error/clawd-error.gif", "play/clawd-skateboarding.gif"] {
            let walking = try XCTUnwrap(SpriteFrames.decode(url: try sprite(path), walking: true))
            XCTAssertFalse(walking.legsWalk, "\(path): no feet to step with")
        }
    }

    func testDecode_walkingInAnOutfit_keepsTheHatInStep() throws {
        let walking = try XCTUnwrap(SpriteFrames.decode(url: try sprite("working/clawd-typing.gif"),
                                                        outfit: .santaHat, walking: true))
        XCTAssertEqual(walking.overlays?.count, walking.frames.count)
    }
}
#endif
