#if canImport(XCTest)
import XCTest
@testable import Clawd

/// No two Clawds showing the same animation, and sixteen colours.
final class SpriteVarietyTests: XCTestCase {

    private func resources() throws -> Bundle {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("sprites").path),
              let bundle = Bundle(url: dir) else { throw XCTSkip("Resources not found") }
        return bundle
    }

    private func animator() throws -> SpriteAnimator {
        SpriteAnimator(imageView: NSImageView(), frameCache: SpriteFrameCache(), bundle: try resources())
    }

    // MARK: - Picking

    func testPick_firstFreeElseLeastShown() {
        XCTAssertEqual(SpriteAnimator.pick(["a", "b", "c"], inUse: [:]), "a")
        XCTAssertEqual(SpriteAnimator.pick(["a", "b", "c"], inUse: ["a": 1]), "b")
        XCTAssertEqual(SpriteAnimator.pick(["a", "b", "c"], inUse: ["a": 2, "b": 1, "c": 1]), "b")
        XCTAssertNil(SpriteAnimator.pick([], inUse: [:]))
    }

    func testCandidates_ownSpriteFirstThenAlternates() throws {
        let a = try animator()
        let bash = a.candidates(state: .working, tool: "Bash")
        XCTAssertEqual(bash.first, "working/clawd-typing.gif")
        XCTAssertEqual(Set(bash).count, bash.count, "no repeats")
        XCTAssertGreaterThanOrEqual(bash.count, 5)
        XCTAssertEqual(a.candidates(state: .awaiting, tool: nil).first, "idle/clawd-bubble.gif")
        XCTAssertTrue(a.candidates(state: .awaiting, tool: nil).contains("idle/clawd-juggling.gif"))
        XCTAssertEqual(a.candidates(state: .asking, tool: nil),
                       ["notification/clawd-notification.gif", "notification/clawd-waving.gif"])
        XCTAssertEqual(Set(a.candidates(state: .thinking, tool: nil)),
                       ["thinking/clawd-thinking.gif", "thinking/clawd-debugger.gif", "thinking/clawd-pondering.gif"])
        XCTAssertEqual(Set(a.candidates(state: .error, tool: nil)), ["error/clawd-error.gif", "error/clawd-dizzy.gif"])
    }

    func testAnimator_avoidsWhatOthersShow() throws {
        let a = try animator()
        a.set(state: .working, tool: "Bash", animated: false, inUse: [:])
        XCTAssertEqual(a.currentSpritePath, "working/clawd-typing.gif")
        a.set(state: .working, tool: "Bash", animated: false, inUse: ["working/clawd-typing.gif": 1])
        XCTAssertNotEqual(a.currentSpritePath, "working/clawd-typing.gif", "someone's already typing")
        XCTAssertTrue(a.currentSpritePath?.hasPrefix("working/") == true)
        a.set(sprite: MascotPlay.danceSprite)
        XCTAssertEqual(a.currentSpritePath, MascotPlay.danceSprite)
    }

    func testTroupe_clawdsInTheSameStateShowDifferentAnimations() throws {
        let bundle = try resources()
        let troupe = MascotTroupe(view: NSView(frame: NSRect(x: 0, y: 0, width: 1400, height: 200)),
                                  metrics: DesktopPetController.metrics(for: .medium), lanes: [0...1400],
                                  outfit: { _ in nil }, spriteBundle: bundle, playful: { false })
        for i in 0..<5 { troupe.add(id: "\(i)", colorSlot: i, isSubagent: false) }
        for state: ClawdState in [.awaiting, .thinking, .sleeping] {
            for i in 0..<3 { troupe.set(state: state, tool: nil, id: "\(i)") }
            let shown = (0..<3).compactMap { troupe.mascots["\($0)"]?.animator.currentSpritePath }
            XCTAssertEqual(Set(shown).count, 3, "\(state): \(shown)")
        }
        for i in 0..<5 { troupe.set(state: .working, tool: "Bash", id: "\(i)") }
        let working = (0..<5).compactMap { troupe.mascots["\($0)"]?.animator.currentSpritePath }
        XCTAssertEqual(Set(working).count, 5, "five sessions running Bash: \(working)")
    }

    // MARK: - Colours

    func testPalette_sixteenDistinctColours_originalFirst() {
        let palette = ClawdColor.palette
        XCTAssertEqual(palette.count, 16)
        XCTAssertEqual(Set(palette.map(\.name)).count, 16)
        XCTAssertTrue(palette[0].isOriginal)
        XCTAssertTrue(palette[0].filters().isEmpty)
        XCTAssertTrue(palette.dropFirst().allSatisfy { !$0.isOriginal && !$0.filters().isEmpty })
        XCTAssertEqual(palette.prefix(8).map(\.hue), [0, 2.4, -2.0, 1.2, -0.9, 3.1, 0.6, -1.4],
                       "the first eight are the original palette, in order")
        XCTAssertEqual(ClawdColor.forSlot(16), palette[0], "wraps around")
        XCTAssertEqual(ClawdColor.forSlot(11).name, "silver")
    }

    func testColour_changesClawdsOrange() throws {
        let orange = CIImage(color: CIColor(red: 0.87, green: 0.53, blue: 0.43)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let context = CIContext()
        func rgb(_ image: CIImage) -> [UInt8] {
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            return Array(pixel.prefix(3))
        }
        let outputs = ClawdColor.palette.map { rgb($0.apply(to: orange)) }
        for i in outputs.indices {
            for j in outputs.indices where j > i {
                let distance = zip(outputs[i], outputs[j]).map { abs(Int($0) - Int($1)) }.reduce(0, +)
                XCTAssertGreaterThan(distance, 30, "\(ClawdColor.palette[i].name) vs \(ClawdColor.palette[j].name)")
            }
        }
        let silver = outputs[11]
        XCTAssertLessThan(silver.max()! - silver.min()!, 6, "silver is grey")
    }
}
#endif
