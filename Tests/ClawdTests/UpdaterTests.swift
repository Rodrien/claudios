#if canImport(XCTest)
import XCTest
@testable import Clawd

/// Which builds update themselves, and how the menu bar says so. The update
/// itself is Sparkle's job.
final class UpdaterTests: XCTestCase {

    func testCanUpdate_needsAFeedAndAKey() {
        XCTAssertTrue(Updater.canUpdate(info: ["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "abc"]))
        XCTAssertFalse(Updater.canUpdate(info: ["SUPublicEDKey": "abc"]), "a build from source has no feed")
        XCTAssertFalse(Updater.canUpdate(info: ["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": ""]))
        XCTAssertFalse(Updater.canUpdate(info: [:]))
    }

    func testUpdater_isNilWhenTheBuildCantUpdate() {
        XCTAssertNil(Updater(info: [:], hooks: .init(
            canRemindInMenuBar: { true }, canRestart: { true }, onChange: {})))
    }

    func testBadge_sessionsComeBeforeUpdates() {
        XCTAssertEqual(StatusMenu.badge(attentionCount: 0, updateWaiting: false), "")
        XCTAssertEqual(StatusMenu.badge(attentionCount: 0, updateWaiting: true), "↑")
        XCTAssertEqual(StatusMenu.badge(attentionCount: 2, updateWaiting: true), "2")
    }
}
#endif
