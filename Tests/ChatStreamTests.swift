import XCTest
@testable import Casita

final class ChatStreamTests: XCTestCase {
    func testPreviewAndResultRequireCompleteEventBoundary() throws {
        var parser = ChatStreamParser()
        XCTAssertNil(try parser.consume("event: preview\r"))
        XCTAssertNil(try parser.consume(#"data: {"answer":"Hello"}"#))
        guard case .preview(let text)? = try parser.consume("") else { return XCTFail("Expected preview") }
        XCTAssertEqual(text,"Hello")
        XCTAssertNil(try parser.consume("event: result"))
        XCTAssertNil(try parser.consume(#"data: {"answer":"Done","actions":[{"id":"light.living_room","on":true,"brightness":30}]}"#))
        guard case .result(let reply)? = try parser.consume("") else { return XCTFail("Expected result") }
        XCTAssertEqual(reply.answer,"Done")
        XCTAssertEqual(reply.actions.first?.brightness,30)
    }

    func testMultilineDataAndTerminalError() throws {
        var parser = ChatStreamParser()
        XCTAssertNil(try parser.consume(": keepalive"))
        XCTAssertNil(try parser.consume("event: preview"))
        XCTAssertNil(try parser.consume("data: {"))
        XCTAssertNil(try parser.consume(#"data: "answer":"Hello\nworld"}"#))
        guard case .preview(let text)? = try parser.consume("") else { return XCTFail("Expected preview") }
        XCTAssertEqual(text,"Hello\nworld")
        XCTAssertNil(try parser.consume("event: error"))
        XCTAssertNil(try parser.consume(#"data: {"error":"No valid reply."}"#))
        guard case .failure(let error)? = try parser.consume("") else { return XCTFail("Expected terminal error") }
        XCTAssertEqual(error,"No valid reply.")
    }

    func testUnknownAndMalformedEventsDoNotYieldPlans() throws {
        var parser = ChatStreamParser()
        XCTAssertNil(try parser.consume("event: unknown"))
        XCTAssertNil(try parser.consume("data: ignored"))
        XCTAssertNil(try parser.consume(""))
        XCTAssertNil(try parser.consume("event: result"))
        XCTAssertNil(try parser.consume("data: {}"))
        XCTAssertThrowsError(try parser.consume(""))
        XCTAssertThrowsError(try parser.consume(String(repeating:"a",count:32_769)))
    }
}
