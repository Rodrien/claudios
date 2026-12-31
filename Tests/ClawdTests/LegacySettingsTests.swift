#if canImport(XCTest)
import XCTest
@testable import Clawd

final class LegacySettingsTests: XCTestCase {
    private let old = "ClawdTests.legacy.old", new = "ClawdTests.legacy.new"
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: new)
        clear()
    }

    override func tearDown() { clear() }

    private func clear() {
        for name in [old, new] { UserDefaults.standard.removePersistentDomain(forName: name) }
    }

    func testCarryOver_copiesOldSettingsWithoutOverwritingNewOnes() {
        defaults.setPersistentDomain(["desktopPet": "besideDock", "desktopPetSize": "small"], forName: old)
        defaults.set("large", forKey: "desktopPetSize")
        Preferences.carryOverLegacySettings(from: old, to: defaults)
        XCTAssertEqual(defaults.string(forKey: "desktopPet"), "besideDock")
        XCTAssertEqual(defaults.string(forKey: "desktopPetSize"), "large")
    }

    func testCarryOver_happensOnlyOnce() {
        Preferences.carryOverLegacySettings(from: old, to: defaults)
        defaults.setPersistentDomain(["desktopPet": "besideDock"], forName: old)
        Preferences.carryOverLegacySettings(from: old, to: defaults)
        XCTAssertNil(defaults.object(forKey: "desktopPet"))
    }
}
#endif
