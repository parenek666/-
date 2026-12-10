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
}
