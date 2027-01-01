import Foundation
import Testing
import Aria2IntegrationCore
@testable import Aria2IntegrationShare

@Suite("Downloads summary")
struct DownloadsSummaryTests {
    private static let stat = #"[{"downloadSpeed":"2048","uploadSpeed":"10","numActive":"2","numWaiting":"1","numStopped":"0","numStoppedTotal":"0"}]"#
    private static let torrent = #"{"gid":"a","status":"active","completedLength":"50","totalLength":"200","files":[{"path":"/dl/x/1.iso","uris":[]}],"bittorrent":{"info":{"name":"Ubuntu"}}}"#
    private static let windowsFile = #"{"gid":"b","status":"active","completedLength":"0","totalLength":"0","files":[{"path":"C:\\dl\\movie.mkv","uris":[]}]}"#
    private static let waitingFile = #"{"gid":"c","status":"paused","completedLength":"1","totalLength":"4","files":[{"path":"","uris":[{"uri":"https://example.com/file.zip","status":"waiting"}]}]}"#

    private func server(answering result: String, secret: String = "") -> Aria2Server {
        let server = Aria2Server(host: "\(UUID().uuidString.lowercased()).test", secret: secret)
        StubURLProtocol.register(.json(#"{"jsonrpc":"2.0","id":"1","result":\#(result)}"#), for: server.host)
        return server
    }

    @Test("Reads the speeds, the counts and the downloads, active ones first")
    func summary() async throws {
        let server = server(answering: "[\(Self.stat),[[\(Self.torrent),\(Self.windowsFile)]],[[\(Self.waitingFile)]]]")

        let summary = try await server.downloadsSummary(limit: 5, configuration: StubURLProtocol.configuration())

        #expect(summary == DownloadsSummary(downloadSpeed: 2048, uploadSpeed: 10, activeCount: 2, waitingCount: 1, downloads: [
            .init(id: "a", name: "Ubuntu", isActive: true, completedLength: 50, totalLength: 200),
            .init(id: "b", name: "movie.mkv", isActive: true, completedLength: 0, totalLength: 0),
            .init(id: "c", name: "file.zip", isActive: false, completedLength: 1, totalLength: 4),
        ]))
        #expect(summary.downloads.map(\.progress) == [0.25, nil, 0.25])
    }

    @Test("Returns no more downloads than asked, and keeps the counts")
    func limit() async throws {
        let server = server(answering: "[\(Self.stat),[[\(Self.torrent),\(Self.windowsFile)]],[[\(Self.waitingFile)]]]")

        let summary = try await server.downloadsSummary(limit: 1, configuration: StubURLProtocol.configuration())

        #expect(summary.downloads.map(\.id) == ["a"])
        #expect(summary.activeCount == 2)
    }

    @Test("Sends the secret with each call")
    func secret() async throws {
        let server = server(answering: "[\(Self.stat),[[]],[[]]]", secret: "s3cr3t")

        _ = try await server.downloadsSummary(limit: 3, configuration: StubURLProtocol.configuration())

        let body = try #require(StubURLProtocol.requests(for: server.host).first?.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["method"] as? String == "system.multicall")
        let calls = try #require((json["params"] as? [[[String: Any]]])?.first)
        #expect(calls.map { $0["methodName"] as? String } == ["aria2.getGlobalStat", "aria2.tellActive", "aria2.tellWaiting"])
        #expect(calls.allSatisfy { ($0["params"] as? [Any])?.first as? String == "token:s3cr3t" })
    }

    @Test("Throws the error of a call, e.g. when the secret is wrong")
    func callError() async {
        let error = #"{"code":1,"message":"Unauthorized"}"#
        let server = server(answering: "[\(error),\(error),\(error)]")

        await #expect(throws: Aria2RPCError(code: 1, message: "Unauthorized")) {
            try await server.downloadsSummary(limit: 3, configuration: StubURLProtocol.configuration())
        }
    }

    @Test("Throws when the result is not the one of the calls")
    func unexpectedResult() async {
        let server = server(answering: #""OK""#)

        await #expect(throws: Aria2ServerError.unexpectedResponse) {
            try await server.downloadsSummary(limit: 3, configuration: StubURLProtocol.configuration())
        }
    }
}
