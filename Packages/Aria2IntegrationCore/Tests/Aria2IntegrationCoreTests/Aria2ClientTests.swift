import Foundation
import Testing
import Aria2IntegrationCore
@testable import Aria2IntegrationShare

/// Answers requests from canned responses registered per host, so suites can run in parallel.
final class StubURLProtocol: URLProtocol {
    enum Response {
        case http(status: Int, body: String)
        case failure(URLError.Code)

        static func json(_ json: String) -> Response { .http(status: 200, body: json) }
    }

    private static let lock = NSLock()
    private static var responses: [String: Response] = [:]
    private static var requests: [String: [(request: URLRequest, body: Data)]] = [:]

    /// - Parameter method: answers only this JSON-RPC method, instead of all of them.
    static func register(_ response: Response, for host: String, method: String = "") {
        lock.withLock { responses[host + method] = response }
    }

    static func requests(for host: String) -> [(request: URLRequest, body: Data)] {
        lock.withLock { requests[host] ?? [] }
    }

    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let host = request.url?.host() ?? ""
        let body = request.httpBody ?? Self.read(request.httpBodyStream)
        let response = Self.lock.withLock {
            Self.requests[host, default: []].append((request, body))
            let method = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["method"] as? String ?? ""
            return Self.responses[host + method] ?? Self.responses[host]
        }

        switch response {
        case let .http(status, body):
            let http = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
        }
    }

    private static func read(_ stream: InputStream?) -> Data {
        guard let stream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

@Suite("Aria2 client")
struct Aria2ClientTests {
    private static let success = #"{"jsonrpc":"2.0","id":"1","result":"2089b05ecca3d829"}"#

    /// Every test uses its own host so the stub can tell requests apart.
    private func server(secret: String = "", secure: Bool = false, port: Int = 6800, path: String = "/jsonrpc",
                        rpcParameters: [String: String] = [:]) -> Aria2Server {
        Aria2Server(secure: secure, host: "\(UUID().uuidString.lowercased()).test", port: port, path: path,
                    secret: secret, rpcParameters: rpcParameters)
    }

    private func sentRequest(to server: Aria2Server) throws -> (url: URL?, method: String, params: [Any]) {
        let requests = StubURLProtocol.requests(for: server.host)
        try #require(requests.count == 1)
        let json = try #require(try JSONSerialization.jsonObject(with: requests[0].body) as? [String: Any])
        return (requests[0].request.url, json["method"] as? String ?? "", json["params"] as? [Any] ?? [])
    }

    @Test("addUri sends the URI and the RPC parameters without a token when there is no secret")
    func addUriWithoutSecret() async throws {
        let server = server(rpcParameters: ["dir": "/downloads"])
        StubURLProtocol.register(.json(Self.success), for: server.host)

        try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())

        let request = try sentRequest(to: server)
        #expect(request.url?.absoluteString == "http://\(server.host):6800/jsonrpc")
        #expect(request.method == "aria2.addUri")
        #expect(request.params.count == 2)
        #expect(request.params.first as? [String] == ["https://example.com/file.mkv"])
        #expect(request.params.last as? [String: String] == ["dir": "/downloads"])
    }

    @Test("Sends the secret as the first parameter")
    func addUriWithSecret() async throws {
        let server = server(secret: "s3cr3t")
        StubURLProtocol.register(.json(Self.success), for: server.host)

        try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())

        let request = try sentRequest(to: server)
        #expect(request.params.count == 3)
        #expect(request.params.first as? String == "token:s3cr3t")
        #expect(request.params[1] as? [String] == ["https://example.com/file.mkv"])
    }

    @Test("Uses HTTPS, the port and the path of the server")
    func usesServerURL() async throws {
        let server = server(secure: true, port: 8443, path: "/aria2/jsonrpc")
        StubURLProtocol.register(.json(Self.success), for: server.host)

        try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())

        #expect(try sentRequest(to: server).url?.absoluteString == "https://\(server.host):8443/aria2/jsonrpc")
    }

    @Test("addTorrent sends the torrent in base64, no web seed and the RPC parameters")
    func addTorrent() async throws {
        let server = server(rpcParameters: ["dir": "/torrents"])
        StubURLProtocol.register(.json(Self.success), for: server.host)
        let torrent = Data("d4:infod4:name6:ubuntuee".utf8)

        try await server.addTorrent(torrent, configuration: StubURLProtocol.configuration())

        let request = try sentRequest(to: server)
        #expect(request.method == "aria2.addTorrent")
        #expect(request.params.count == 3)
        #expect(request.params[0] as? String == torrent.base64EncodedString())
        #expect((request.params[1] as? [Any])?.isEmpty == true)
        #expect(request.params[2] as? [String: String] == ["dir": "/torrents"])
    }

    @Test("addMetalink sends the metalink in base64, then the RPC parameters")
    func addMetalink() async throws {
        let server = server(rpcParameters: ["dir": "/metalinks"])
        StubURLProtocol.register(.json(Self.success), for: server.host)
        let metalink = Data("<metalink/>".utf8)

        try await server.addMetalink(metalink, configuration: StubURLProtocol.configuration())

        let request = try sentRequest(to: server)
        #expect(request.method == "aria2.addMetalink")
        #expect(request.params.count == 2)
        #expect(request.params[0] as? String == metalink.base64EncodedString())
        #expect(request.params[1] as? [String: String] == ["dir": "/metalinks"])
    }

    @Test("Pauses and resumes all the downloads")
    func pauseAndResume() async throws {
        let server = server(secret: "s3cr3t")
        StubURLProtocol.register(.json(#"{"jsonrpc":"2.0","id":"1","result":"OK"}"#), for: server.host)

        try await server.pauseAll(configuration: StubURLProtocol.configuration())
        #expect(try sentRequest(to: server).params as? [String] == ["token:s3cr3t"])
        try await server.unpauseAll(configuration: StubURLProtocol.configuration())

        #expect(try sentMethods(to: server) == ["aria2.pauseAll", "aria2.unpauseAll"])
    }

    private static let payloads: [SharedPayload] = [
        .uri("https://example.com/a.zip"), .torrent(Data("t".utf8), name: "b.torrent"), .metalink(Data("m".utf8), name: "c.meta4"),
    ]

    private func sentMethods(to server: Aria2Server) throws -> [String?] {
        try StubURLProtocol.requests(for: server.host).map {
            try (JSONSerialization.jsonObject(with: $0.body) as? [String: Any])?["method"] as? String
        }
    }

    @Test("Adds several downloads in order")
    func addSeveral() async throws {
        let server = server()
        StubURLProtocol.register(.json(Self.success), for: server.host)

        let (remaining, error) = await server.add(Self.payloads, configuration: StubURLProtocol.configuration())

        #expect(remaining.isEmpty)
        #expect(error == nil)
        #expect(try sentMethods(to: server) == ["aria2.addUri", "aria2.addTorrent", "aria2.addMetalink"])
    }

    @Test("Adds the other downloads when aria2 refuses one, and returns the refused one")
    func addSeveralWithRefusal() async throws {
        let server = server()
        StubURLProtocol.register(.json(Self.success), for: server.host)
        StubURLProtocol.register(.json(#"{"jsonrpc":"2.0","id":"1","error":{"code":1,"message":"Bad torrent"}}"#),
                                 for: server.host, method: "aria2.addTorrent")

        let (remaining, error) = await server.add(Self.payloads, configuration: StubURLProtocol.configuration())

        #expect(remaining == [Self.payloads[1]])
        #expect(error as? Aria2RPCError == Aria2RPCError(code: 1, message: "Bad torrent"))
        #expect(try sentMethods(to: server).count == 3)
    }

    @Test("Stops at the first download when the server cannot be reached, and returns the ones not added")
    func addSeveralUnreachable() async throws {
        let server = server()
        StubURLProtocol.register(.json(Self.success), for: server.host)
        StubURLProtocol.register(.failure(.networkConnectionLost), for: server.host, method: "aria2.addTorrent")

        let (remaining, error) = await server.add(Self.payloads, configuration: StubURLProtocol.configuration())

        #expect(remaining == Array(Self.payloads[1...]))
        #expect((error as? URLError)?.code == .networkConnectionLost)
        #expect(try sentMethods(to: server) == ["aria2.addUri", "aria2.addTorrent"])
    }

    @Test("Throws the aria2 error returned in the JSON-RPC body")
    func throwsRPCError() async {
        let server = server(secret: "wrong")
        StubURLProtocol.register(.json(#"{"jsonrpc":"2.0","id":"1","error":{"code":1,"message":"Unauthorized"}}"#), for: server.host)

        await #expect(throws: Aria2RPCError(code: 1, message: "Unauthorized")) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Throws the system error, not Alamofire's wrapper, when the server cannot be reached")
    func throwsTransportError() async {
        let server = server()
        StubURLProtocol.register(.failure(.cannotConnectToHost), for: server.host)

        let error = await #expect(throws: URLError.self) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }

        #expect(error?.code == .cannotConnectToHost)
        #expect(error?.localizedDescription.contains("URLSessionTask") == false)
    }

    @Test("Throws the aria2 error even when it comes with an HTTP 400 status, as aria2 sends it")
    func throwsRPCErrorWithBadRequestStatus() async {
        let server = server(secret: "wrong")
        StubURLProtocol.register(.http(status: 400, body: #"{"jsonrpc":"2.0","id":"1","error":{"code":1,"message":"Unauthorized"}}"#), for: server.host)

        await #expect(throws: Aria2RPCError(code: 1, message: "Unauthorized")) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Throws the HTTP status when the server does not answer with a JSON-RPC body")
    func throwsHTTPStatus() async {
        let server = server(path: "/wrong")
        StubURLProtocol.register(.http(status: 404, body: "<html>Not Found</html>"), for: server.host)

        await #expect(throws: Aria2ServerError.httpStatus(404)) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Throws when a 200 response is not a JSON-RPC result", arguments: ["<html>Welcome</html>", #"{"status":"ok"}"#])
    func throwsUnexpectedResponse(body: String) async {
        let server = server()
        StubURLProtocol.register(.json(body), for: server.host)

        await #expect(throws: Aria2ServerError.unexpectedResponse) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Rejects a port outside 1...65535 without sending anything", arguments: [0, -1, 68000])
    func rejectsInvalidPort(port: Int) async {
        let server = server(port: port)

        await #expect(throws: Aria2ServerError.invalidPort(port)) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
        #expect(StubURLProtocol.requests(for: server.host).isEmpty)
    }

    @Test("Rejects a host that cannot form a URL instead of crashing", arguments: ["fe80::1", "nas local", "http://nas.local"])
    func rejectsInvalidHost(host: String) async {
        let server = Aria2Server(host: host)

        await #expect(throws: Aria2ServerError.invalidAddress) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Accepts IP addresses and host names", arguments: ["[::1]", "192.168.1.10", "NAS.local"])
    func acceptsValidHost(host: String) async {
        let server = Aria2Server(host: host)

        // Nothing answers in the stub, so only the address check is under test here.
        await #expect(throws: URLError.self) {
            try await server.addUri("https://example.com/file.mkv", configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Describes aria2 errors for the user")
    func errorDescription() {
        #expect(Aria2RPCError(code: 1, message: "Unauthorized").localizedDescription == "aria2 error 1: Unauthorized")
    }
}
