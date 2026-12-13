import XCTest
@testable import Synapse

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do { let (response, data) = try Self.handler!(request); client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed); client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self) }
        catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}
final class AIServiceTests: XCTestCase {
    func service() -> AIService {
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [MockURLProtocol.self]
        return AIService(session: URLSession(configuration: c), keyProvider: { "test-key" })
    }
    func testUsesConfiguredHTTPSOriginAndReadsUsage() async throws {
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://provider.example/v1/chat/completions")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
            let body: [String: Any] = ["choices": [["message": ["content": "Ответ"]]], "usage": ["prompt_tokens": 12, "completion_tokens": 8]]
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, try JSONSerialization.data(withJSONObject: body))
        }
        var p = Preferences(); p.apiBase = "https://provider.example/v1"; p.model = "example-model"
        let r = try await service().complete(messages: [["role":"user","content":"1+1"]], preferences: p, usedToday: 0)
        XCTAssertEqual(r.text, "Ответ"); XCTAssertEqual(r.usage.input, 12); XCTAssertEqual(r.usage.output, 8)
    }
    func testDailyLimitBlocksNetwork() async {
        MockURLProtocol.handler = { _ in XCTFail("No request should be sent"); throw SynapseError.message("Unexpected request") }
        var p = Preferences(); p.model = "example"
        do { _ = try await service().complete(messages: [], preferences: p, usedToday: p.dailyTokenLimit); XCTFail("Must reject over budget") }
        catch { XCTAssertTrue(error.localizedDescription.contains("лимит")) }
    }
    func testHTTPBaseIsRejectedBeforeSendingKey() async {
        MockURLProtocol.handler = { _ in XCTFail("Secret must not leave the device over HTTP"); throw SynapseError.message("Unexpected request") }
        var p = Preferences(); p.model = "example"; p.apiBase = "http://unsafe.example/v1"
        do { _ = try await service().complete(messages: [], preferences: p, usedToday: 0); XCTFail("Must reject HTTP") }
        catch { XCTAssertTrue(error.localizedDescription.contains("HTTPS")) }
    }
    func testProviderFailureDoesNotExposeResponseBody() async {
        MockURLProtocol.handler = { request in (HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, Data("private-school-data".utf8)) }
        var p = Preferences(); p.model = "example"
        do { _ = try await service().complete(messages: [], preferences: p, usedToday: 0); XCTFail("Must reject invalid response") }
        catch { XCTAssertFalse(error.localizedDescription.contains("private-school-data")); XCTAssertTrue(error.localizedDescription.contains("401")) }
    }

    func testInterruptedRequestAndOverloadedServerUseBackup() async throws {
        for code in [0,503,429] {
            var p = Preferences()
            p.apiBase = "https://provider.example/v1/chat/completions/"
            p.model = "first"; p.fallbackModel = "backup"
            var count = 0
            MockURLProtocol.handler = { req in
                count += 1
                XCTAssertEqual(req.url?.absoluteString, "https://provider.example/v1/chat/completions")
                if count == 1 && code == 0 { throw URLError(.networkConnectionLost) }
                let d = try JSONSerialization.data(withJSONObject: ["choices":[["message":["content":"ok"]]]])
                return (HTTPURLResponse(url:req.url!,statusCode: count == 1 ? code : 200,httpVersion:nil,headerFields:nil)!, d)
            }
            let r = try await service().complete(messages:[],preferences:p,usedToday:0)
            XCTAssertEqual(count,2)
            XCTAssertEqual(r.usage.model,"backup")
        }
    }
    func testOfflineAndAuthDoNotSwitch() {
        XCTAssertTrue(AIService.transient(URLError(.notConnectedToInternet)))
        XCTAssertFalse(AIService.canSwitch(URLError(.notConnectedToInternet)))
        XCTAssertFalse(AIService.canSwitch(ProviderPause(code:401)))
        XCTAssertFalse(AIService.canSwitch(ProviderPause(code:403)))
        XCTAssertFalse(AIService.canSwitch(URLError(.cancelled)))
    }
    func testTextbookReferencesAndStandaloneTask() throws {
        for s in ["§ 22", "стр. 71 упр. 6", "№ 304", "см. фото"] { XCTAssertNotNil(Homework.missingSource(s)) }
        XCTAssertNil(Homework.missingSource("пар.22 выписать в тетрадь хронологию колонизации стран Африки"))
        XCTAssertNil(Homework.missingSource("Решить 2x + 5 = 7"))
        let response = try JSONDecoder().decode(SolutionPayload.self, from: Data(#"{"needsClarification":true,"question":"Нужна страница 71"}"#.utf8))
        XCTAssertEqual(response.question,"Нужна страница 71")
    }

    func testDiaryGrades() {
        let rows:[[String:Any]] = [["id":1,"mark":["mark":4]],["id":2,"mark":"5"],["id":3,"mark":"Н"]]
        let lesson:[String:Any] = ["subjectName":"Химия","assignments":rows]
        let day:[String:Any] = ["date":"2026-12-03","lessons":[lesson]]
        let points = SGONormalizer.grades(["weekDays":[day]])
        XCTAssertEqual(points.count,2)
        XCTAssertEqual(GradeMath.mean(points),"4,50")
        XCTAssertEqual(GradeMath.mean([]),"—")
    }
    func testOfficialResults() {
        let result = GradeMath.parse([["№","Предмет","Средний балл","1 четверть","Год"],["1","Химия","4","5",""]])
        XCTAssertEqual(result.count,1)
        XCTAssertEqual(result.first?.value,"5")
    }
    func testFindShortReference() {
        let m = Material(title:"Книга",subject:"Рус. яз.",kind:.textbook,text:"[Страница 7]\nпостороннее\n\n[Страница 17]\n№ 22 нужный текст")
        XCTAssertTrue(MaterialReader.relevantText(subject:"Русский язык",query:"упр. 22",materials:[m]).contains("нужный"))
        XCTAssertEqual(MaterialReader.pageNumber("Стр. 17 упр 22"),17)
    }
    func testAIBlocks() throws {
        let answer = try AIService.structured(SolutionPayload.self,"Ответ:\n```json\n{\"solution\":\"42\"}\n```")
        XCTAssertEqual(answer.solution,"42")
        XCTAssertEqual(AIService.content([["text":"42"]]),"42")
    }
}
