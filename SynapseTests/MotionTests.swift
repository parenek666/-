import XCTest
@testable import Synapse

final class MotionTests: XCTestCase {
    func testAllHeadlineStylesHaveAnAutomaticRoute() {
        let variants = Set(MotionEngine.Stage.allCases.map { $0.headline.rawValue })
        XCTAssertEqual(variants, Set(MotionEngine.Letter.allCases.map(\.rawValue)))
        XCTAssertGreaterThanOrEqual(variants.count, 10)
        XCTAssertEqual(MotionEngine.Stage.allCases.count, 14)
    }
    func testStaggerHasUpperBound() {
        XCTAssertEqual(MotionEngine.delay(-2), 0)
        XCTAssertLessThan(MotionEngine.delay(2000), 0.25)
        XCTAssertLessThan(MotionEngine.delay(1), MotionEngine.delay(2))
    }
    func testTravelReturnsToRestAfterContact() {
        XCTAssertEqual(TravelStrain.envelope(0), 0)
        XCTAssertGreaterThan(TravelStrain.envelope(0.38), 0)
        XCTAssertLessThan(TravelStrain.envelope(0.8), 0)
        XCTAssertEqual(TravelStrain.envelope(1), 0)
        XCTAssertEqual(TravelStrain.envelope(1.1), 0)
    }
    func testMovingWallpaperIndices() {
        var p = Preferences()
        for i in 0..<36 {
            p.wallIndex = i
            XCTAssertEqual(p.activeWall, i)
        }
        p.wallIndex = 36
        XCTAssertTrue((0..<20).contains(p.activeWall))
    }
    @MainActor func testDiaryModeKeepsSceneAndMapsShortcuts() throws {
        var p = Preferences()
        p.selectScene(20)
        p.diaryMode = true
        var restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(restored.skin, .mist)
        XCTAssertEqual(DiaryShell.index(-1), 0)
        XCTAssertEqual(DiaryShell.index(4), 1)
        XCTAssertEqual(DiaryShell.index(1), 2)
        restored.diaryMode = false
        XCTAssertEqual(restored.skin, .prism)
        XCTAssertEqual(restored.activeScene, 20)
        XCTAssertLessThan(MotionEngine.delay(6), 0.1)
    }
    func testAccessiblePresentation() {
        var p = Preferences()
        XCTAssertFalse(MotionEngine.allowed(p, true))
        p.motion = false
        XCTAssertFalse(MotionEngine.allowed(p, false))
        p.motion = true
        p.economy = true
        XCTAssertFalse(MotionEngine.allowed(p, false))
    }
    func testTextOrderAndGraphemes() {
        XCTAssertEqual(MotionText.ranks("ё👩🏽‍🚀А", .scan), [1, 0.5, 0])
        XCTAssertEqual(MotionText.ranks("Урок дня", .words), [0, 0, 0, 0, 1, 1, 1, 1])
        XCTAssertEqual(MotionText.ranks("АБВ", .tracking), [1, 0, 1])
        XCTAssertEqual(MotionText.ranks("", .type), [])
    }
    func testGlyphProgressConverges() {
        for spread in [0.52, 0.81] {
            for i in 0...52 {
                let r = Double(i) / 52
                XCTAssertEqual(MotionEngine.fraction(0, rank: r, spread: spread), 0)
                XCTAssertEqual(MotionEngine.fraction(1, rank: r, spread: spread), 1)
            }
        }
    }
}
