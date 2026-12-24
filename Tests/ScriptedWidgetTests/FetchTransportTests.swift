import Foundation
import Testing

@testable import ScriptedWidgetRuntime

/// The client's limits, and the `URLSession` delegate against canned responses. Nothing here
/// touches the network.
@Suite("Scripted fetch transport")
struct FetchTransportTests {
    private let url = URL(string: "https://api.example.com/data")!

    // MARK: Client

    @Test func stopsAfterTooManyRedirects() async {
        var limits = ScriptedWidgetLimits()
        limits.maxRedirects = 2
        let transport = FakeTransport { _ in
            ScriptedHTTPResponse(status: 302, headers: ["location": "/again"], body: Data())
        }
        let error = await clientError(transport, limits: limits)
        #expect(error == .fetchFailed("the response was redirected more than 2 times."))
        #expect(transport.calls.count == 3)
    }

    @Test func refusesABodyTheTransportLetThrough() async {
        var limits = ScriptedWidgetLimits()
        limits.maxFetchBytes = 4
        let transport = FakeTransport { _ in
            ScriptedHTTPResponse(status: 200, headers: [:], body: Data("hello".utf8))
        }
        let error = await clientError(transport, limits: limits)
        #expect(error == .fetchFailed("the response is 5 bytes; the most allowed is 4."))
    }

    @Test func passesOnTheTransportsFailure() async {
        let transport = FakeTransport { _ in
            ScriptedHTTPResponse(status: 0, headers: [:], body: Data(), failure: "the request timed out.")
        }
        #expect(await clientError(transport) == .fetchFailed("the request timed out."))
    }

    // MARK: Payload

    @Test func payloadCarriesStatusHeadersAndText() throws {
        let response = ScriptedFetchResponse(status: 404, headers: ["x-a": "1"], body: Data("héllo".utf8))
        let object = try JSONSerialization.jsonObject(with: Data(response.payload().utf8)) as? [String: Any]
        #expect(object?["status"] as? Int == 404)
        #expect(object?["headers"] as? [String: String] == ["x-a": "1"])
        #expect(object?["body"] as? String == "héllo")
    }

    @Test func payloadRefusesBytesThatAreNotText() {
        let response = ScriptedFetchResponse(status: 200, headers: [:], body: Data([0xFF, 0xFE]))
        #expect(throws: ScriptedWidgetError.fetchFailed("the response isn't UTF-8 text.")) {
            try response.payload()
        }
    }

    // MARK: URLSession delegate

    @Test func returnsTheResponseWithLowercasedHeaders() async {
        let response = await send(.reply(status: 200, headers: ["X-Name": "Dock"], body: Data("ok".utf8)))
        #expect(response.failure == nil)
        #expect(response.status == 200)
        #expect(response.headers["x-name"] == "Dock")
        #expect(response.body == Data("ok".utf8))
    }

    @Test func refusesADeclaredLengthOverTheCap() async {
        let response = await send(
            .reply(status: 200, headers: ["Content-Length": "100"], body: Data()), cap: 10)
        #expect(response.failure == "the response is 100 bytes; the most allowed is 10.")
        #expect(response.body.isEmpty)
    }

    @Test func refusesABodyThatGrowsPastTheCapWithoutDeclaringIt() async {
        let response = await send(.reply(status: 200, headers: [:], body: Data(repeating: 1, count: 100)), cap: 10)
        #expect(response.failure == "the response is larger than 10 bytes.")
        #expect(response.body.isEmpty)
    }

    @Test func explainsWhyARequestFailed() async {
        #expect(await send(.fail(.timedOut)).failure == "the request timed out.")
        #expect(await send(.fail(.cancelled)).failure == "the request was cancelled.")
        let offline = await send(.fail(.notConnectedToInternet))
        #expect(offline.failure?.isEmpty == false)
        #expect(offline.status == 0)
    }

    // MARK: Helpers

    private func clientError(
        _ transport: FakeTransport, limits: ScriptedWidgetLimits = .default
    ) async -> ScriptedWidgetError? {
        let client = ScriptedFetchClient(transport: transport, limits: limits, patterns: ["api.example.com"])
        do {
            _ = try await client.fetch(url: url, method: "GET", headers: [:], body: nil)
            return nil
        } catch {
            return error
        }
    }

    /// Runs one request through `ScriptedFetchDelegate`, answered by `CannedProtocol`.
    private func send(_ answer: CannedProtocol.Answer, cap: Int = 1000) async -> ScriptedHTTPResponse {
        // Each request gets its own host, so suites running in parallel can't mix up answers.
        let host = "\(UUID().uuidString.lowercased()).example.com"
        CannedProtocol.answers.set(answer, for: host)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CannedProtocol.self]
        let delegate = ScriptedFetchDelegate(maxBytes: cap)
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return await delegate.perform(session: session, request: URLRequest(url: URL(string: "https://\(host)/")!))
    }
}

/// Answers a request from memory, by host.
private final class CannedProtocol: URLProtocol {
    enum Answer: Sendable {
        case reply(status: Int, headers: [String: String], body: Data)
        case fail(URLError.Code)
    }

    final class Answers: @unchecked Sendable {
        private let lock = NSLock()
        private var byHost: [String: Answer] = [:]

        func set(_ answer: Answer, for host: String) { lock.withLock { byHost[host] = answer } }
        func answer(for host: String?) -> Answer? { lock.withLock { byHost[host ?? ""] } }
    }

    static let answers = Answers()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let answer = Self.answers.answer(for: url.host) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        switch answer {
        case let .fail(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case let .reply(status, headers, body):
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}
