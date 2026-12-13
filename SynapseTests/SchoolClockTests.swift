import XCTest
import UIKit
@testable import Synapse

final class SchoolClockTests: XCTestCase {
    let zero = Date(timeIntervalSince1970: 0)
    func testBundledManropeIsRegistered() { XCTAssertNotNil(UIFont(name: "Manrope-ExtraLight", size: 20)) }
    func testLessonEndsAtBellNotOneSecondLater() {
        let l = Lesson(id: "1", subject: "Математика", start: zero, end: zero.addingTimeInterval(2700), room: "1", teacher: "", origin: "test")
        XCTAssertNotNil(SchoolClock.current([l], at: zero))
        XCTAssertNil(SchoolClock.current([l], at: l.end))
    }
    func testConfirmedPhotoOverridesSGOForSameDayOnly() {
        let a = Lesson(id: "sgo1", subject: "Математика", start: zero, end: zero.addingTimeInterval(2700), room: "1", teacher: "", origin: "СГО 73")
        var photo = a; photo.id = "photo1"; photo.origin = "Фото · подтверждено"
        var tomorrow = a; tomorrow.id = "sgo2"; tomorrow.start = zero.addingTimeInterval(86400); tomorrow.end = zero.addingTimeInterval(89100)
        let result = SchoolClock.preferred([a, photo, tomorrow], zone: "UTC")
        XCTAssertEqual(Set(result.map(\.id)), Set(["photo1", "sgo2"]))
    }
    func testPlanAvoidsMultipleOverlappingPersonalBlocks() {
        let work = Homework(subject: "Алгебра", text: "№1", due: zero, estimateMinutes: 20)
        let a = PersonalBlock(title: "Зал", start: zero.addingTimeInterval(600), end: zero.addingTimeInterval(1800))
        let b = PersonalBlock(title: "Монтаж", start: zero.addingTimeInterval(1800), end: zero.addingTimeInterval(3000))
        let result = SchoolClock.plan(work: [work], blocks: [a, b], start: zero)
        XCTAssertEqual(result.first?.start, zero.addingTimeInterval(3300))
    }
    func testPlanIgnoresDoneAndOptionalHomework() {
        var a = Homework(subject: "А", text: "1", due: zero); a.state = .done
        var b = Homework(subject: "Б", text: "2", due: zero); b.optional = true
        XCTAssertTrue(SchoolClock.plan(work: [a, b], blocks: [], start: zero).isEmpty)
    }
    func testUrgentRequiredWorkBeforeOptional() {
        var a = Homework(subject: "А", text: "1", due: zero); a.optional = true
        let b = Homework(subject: "Б", text: "2", due: zero.addingTimeInterval(3600))
        XCTAssertEqual(SchoolClock.sorted([a, b], now: zero).first?.id, b.id)
    }
    func testEstimatesNeedSolutionAndRespectManualOverride() {
        var h = Homework(subject: "История", text: "§ 5", due: zero)
        h.estimate(using: [])
        XCTAssertEqual(h.estimateMinutes, 0)
        XCTAssertTrue(SchoolClock.plan(work: [h], blocks: [], start: zero).isEmpty)
        h.state = .ready; h.solution = "Ответ"
        h.estimate(using: [])
        let first = h.estimateMinutes
        h.solution = String(repeating: "текст ", count: 100)
        h.estimate(using: [])
        XCTAssertGreaterThan(h.estimateMinutes, first)
        h.estimateMinutes = 11; h.manualMinutes = true
        h.estimate(using: [])
        XCTAssertEqual(h.estimateMinutes, 11)
    }
    func testOldSchoolEstimateIsNotTreatedAsRealTime() {
        var sample = AppData()
        sample.homework = [Homework(subject: "А", text: "1", due: zero, estimateMinutes: 20, origin: "СГО 73")]
        sample.updateLegacyDurations()
        XCTAssertEqual(sample.homework.first?.estimateMinutes, 0)
    }
    func testSchoolResumeIsForegroundOnlyAndNeverLoops() {
        for mask in 0..<32 {
            let resume = SchoolEntry.shouldResume(expired: mask & 1 != 0, optedIn: mask & 2 != 0,
                attempted: mask & 4 != 0, active: mask & 8 != 0, blocked: mask & 16 != 0)
            XCTAssertEqual(resume, mask == 11)
        }
        XCTAssertEqual(SchoolEntry.student.host, "sgo.cit73.ru")
        XCTAssertEqual(SchoolEntry.student.scheme, "https")
    }
    func testExactBoundaryDoesNotConflict() {
        var h = Homework(subject: "А", text: "1", due: zero); h.estimateMinutes = 10
        let block = PersonalBlock(title: "Зал", start: zero.addingTimeInterval(600), end: zero.addingTimeInterval(1200))
        XCTAssertEqual(SchoolClock.plan(work: [h], blocks: [block], start: zero).first?.start, zero)
    }
    func testSGOUsesExplicitDeadlineAndLocalTimeZone() throws {
        let fixture: [String: Any] = ["weekDays": [["date": "2026-12-10T00:00:00", "lessons": [["lessonId": 10, "subjectName": "Физика", "startTime": "10:30:00", "endTime": "11:15:00", "assignments": [["id": 99, "typeId": 3, "assignmentName": "§ 18", "dueDate": "2026-12-12T00:00:00"]]]]]]]
        let parsed = try SGONormalizer.parse(fixture, zoneID: "Europe/Ulyanovsk")
        XCTAssertEqual(parsed.0.count, 1); XCTAssertEqual(parsed.1.count, 1)
        XCTAssertEqual(parsed.1[0].id, "sgo-assignment-99")
        let c = SchoolClock.calendar("Europe/Ulyanovsk")
        XCTAssertEqual(c.component(.hour, from: parsed.0[0].start), 10)
        XCTAssertEqual(c.component(.day, from: parsed.1[0].due), 12)
    }
    func testMissingBellTimesDoesNotInventLesson() throws {
        let fixture: [String: Any] = ["weekDays": [["date": "2026-12-10", "lessons": [["subjectName": "Физика", "assignments": [["id": 99, "assignmentName": "§ 18"]]]]]]]
        let p = try SGONormalizer.parse(fixture, zoneID: "Europe/Ulyanovsk")
        XCTAssertTrue(p.0.isEmpty); XCTAssertEqual(p.1.count, 1)
    }
    func testUnknownSchemaFailsVisibly() { XCTAssertThrowsError(try SGONormalizer.parse(["error": "login"], zoneID: "UTC")) }
    func testPersistenceRoundTripPreservesAnswersAndMaterials() throws {
        var d = AppData(); var h = Homework(subject: "Алгебра", text: "№245", due: zero); h.solution = "42"; h.state = .ready; d.homework = [h]
        d.materials = [Material(title: "Учебник", subject: "Алгебра", kind: .textbook, filename: "book.pdf", text: "Страница 7")]
        let restored = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(restored.homework[0].solution, "42"); XCTAssertEqual(restored.materials[0].text, "Страница 7")
    }
}
