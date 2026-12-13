import XCTest
import SwiftUI
import UIKit
@testable import Synapse

final class RebirthTests: XCTestCase {
    func testScenePaletteAndPersistence() throws {
        for i in Preferences.sceneNames.indices {
            var p = Preferences()
            p.selectScene(i)
            let saved = try JSONEncoder().encode(p)
            let restored = try JSONDecoder().decode(Preferences.self, from: saved)
            XCTAssertEqual(restored.activeScene, i)
            XCTAssertEqual(restored.secondaryHex, Preferences.sceneLights[i])
        }
    }
    func testSceneFallbackForOldBackups() {
        var p = Preferences()
        XCTAssertEqual(p.activeScene, 0)
        p.sceneIndex = 99
        XCTAssertEqual(p.activeScene, 0)
        p.selectScene(-1)
        XCTAssertEqual(p.activeScene, 0)
    }
    func testPrismDefaults() {
        let p = Preferences()
        XCTAssertEqual(p.theme, .prism)
        XCTAssertEqual(p.primaryHex, p.theme.primary)
        XCTAssertEqual(p.secondaryHex, p.theme.secondary)
    }
    func testThemeRoundTrip() throws {
        for theme in ThemePreset.allCases {
            var p = Preferences()
            p.apply(theme)
            let data = try JSONEncoder().encode(p)
            let copy = try JSONDecoder().decode(Preferences.self, from: data)
            XCTAssertEqual(copy.theme, theme)
            XCTAssertEqual(copy.primaryHex, p.primaryHex)
        }
    }
    let zero = Date(timeIntervalSince1970: 86400)
    func testFocusPauseRestoreAndResume() throws {
        var f = FocusSession(goal: "§ 2", duration: 300, remaining: 300, deadline: zero.addingTimeInterval(300))
        f.toggle(at: zero.addingTimeInterval(20))
        let encoded = try JSONEncoder().encode(f)
        f = try JSONDecoder().decode(FocusSession.self, from: encoded)
        XCTAssertEqual(f.left(at: zero.addingTimeInterval(420)), 280)
        f.toggle(at: zero.addingTimeInterval(500))
        XCTAssertEqual(f.left(at: zero.addingTimeInterval(750)), 30)
        XCTAssertEqual(f.left(at: zero.addingTimeInterval(780)), 0)
    }
    func testLegacyDataLoads() throws {
        var data = AppData()
        data.preferences.apply(.spectrum)
        data.homework = [Homework(subject: "Химия", text: "§ 2", due: zero)]
        let result = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data))
        XCTAssertNil(result.focus)
        XCTAssertEqual(result.preferences.theme, .spectrum)
        XCTAssertEqual(result.preferences.briefTime, 450)
        XCTAssertEqual(result.homework[0].text, "§ 2")
    }
    func testShortTaskCanFitWhenLongTaskCannot() {
        let long = Homework(id: "a", subject: "А", text: "1", due: zero, estimateMinutes: 45)
        let short = Homework(id: "b", subject: "Б", text: "2", due: zero, estimateMinutes: 5)
        let block = PersonalBlock(title: "Дорога", start: zero.addingTimeInterval(360), end: zero.addingTimeInterval(900))
        let result = SchoolClock.plan(work: [long, short], blocks: [block], start: zero, until: zero.addingTimeInterval(920))
        XCTAssertEqual(result.map(\.id), ["b"])
    }
    func testOverlappingEventsCountOnce() {
        let a = DateInterval(start: zero, duration: 1800)
        let b = DateInterval(start: zero.addingTimeInterval(900), duration: 1800)
        XCTAssertEqual(SchoolClock.freeMinutes(from: zero, until: zero.addingTimeInterval(3600), busy: [b,a]), 15)
    }
    func testLocalCommands() {
        XCTAssertEqual(LocalAction.match("Открой расписание"), .schedule)
        XCTAssertEqual(LocalAction.match("Запусти таймер на 10 минут"), .focus(10))
        XCTAssertNil(LocalAction.match("Теорема Виета"))
    }
    func testTokenEstimateCountsInput() {
        XCTAssertGreaterThan(AIService.estimate([["content": "текст"]]), AIService.estimate([]))
    }
    func testContextIgnoresUnrelatedMaterials() {
        let m = Material(title: "А", subject: "История", kind: .textbook, text: "Реформа")
        XCTAssertTrue(MaterialReader.relevantText(subject: "История", query: "Другая тема", materials: [m]).isEmpty)
    }
    @MainActor func testReviewScreens() {
        let now = Date()
        var sample = AppData()
        sample.preferences.onboarded = true
        sample.homework = [Homework(subject: "Алгебра", text: "Решить квадратные уравнения, № 304–307", due: now.addingTimeInterval(86400))]
        sample.lessons = [Lesson(id: "one", subject: "Геометрия", start: now.addingTimeInterval(-1200), end: now.addingTimeInterval(1500), room: "312", teacher: "А. В. Орлова", origin: "Тест")]
        for theme in [ThemePreset.obsidian, .porcelain, .mist] {
            sample.preferences.diaryMode = theme == .mist
            sample.preferences.apply(theme)
            for tab in 0...(theme == .mist ? 4 : 6) {
                if theme == .mist { sample.preferences.diaryStyle = tab % 5 }
                let model = AppStore(preview: sample)
                model.tab = tab
                if tab == 5 { model.data.preferences.onboarded = false }
                if tab == 6 { model.data.focus = FocusSession(goal: "", duration: 300, remaining: 300, deadline: now.addingTimeInterval(300)) }
                let view = Group {
                    if tab == 6 { FocusView() } else { RootView() }
                }.environmentObject(model).environment(\.colorScheme, sample.preferences.skin.light ? .light : .dark)
                    .environment(\.dynamicTypeSize, theme.light ? .xxLarge : .large)
                let controller = UIHostingController(rootView: view)
                let window = UIWindow(frame: CGRect(x: 0, y: 0, width: theme.light ? 375 : 393, height: theme.light ? 812 : 852))
                window.rootViewController = controller
                window.isHidden = false
                controller.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(1.38))
                let image = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { _ in
                    controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
                }
                let shot = XCTAttachment(image: image)
                shot.name = "\(theme.rawValue)-\(tab)"; shot.lifetime = .keepAlways; add(shot)
                window.isHidden = true
            }
        }
    }
}
