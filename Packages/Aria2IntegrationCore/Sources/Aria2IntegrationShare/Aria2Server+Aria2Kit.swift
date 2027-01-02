import Alamofire
import Aria2IntegrationCore
import Aria2Kit
import Foundation

public struct Aria2RPCError: LocalizedError, Equatable {
    public let code: Int
    public let message: String

    public var errorDescription: String? { String(localized: "aria2 error \(code): \(message)", bundle: .module) }
}

/// The server answered, but not like an aria2 JSON-RPC endpoint, or its settings cannot form a URL.
public enum Aria2ServerError: LocalizedError, Equatable {
    case invalidAddress
    case invalidPort(Int)
    case httpStatus(Int)
    case unexpectedResponse

    public var errorDescription: String? {
        switch self {
        case .invalidAddress: String(localized: "The server address is not valid. Check its host and path.", bundle: .module)
        // Passed as strings, as numbers would be grouped (68,000).
        case let .invalidPort(port): String(localized: "The server port \(String(port)) is not valid.", bundle: .module)
        case let .httpStatus(status): String(localized: "The server answered with HTTP \(String(status)). Check its path.", bundle: .module)
        case .unexpectedResponse: String(localized: "The server did not answer like aria2. Check its host, port and path.", bundle: .module)
        }
    }
}

extension URLSessionConfiguration {
    /// Gives up quickly, for widgets and shortcuts: the system gives them little time.
    public static var shortTimeout: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        return configuration
    }
}

extension Aria2Server {
    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func addUri(_ uri: String, configuration: URLSessionConfiguration? = nil) async throws {
        try await call(.addUri, params: [AnyEncodable([uri]), AnyEncodable(rpcParameters)], configuration: configuration)
    }

    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func addTorrent(_ torrent: Data, configuration: URLSessionConfiguration? = nil) async throws {
        try await call(.addTorrent, params: [
            AnyEncodable(torrent.base64EncodedString()),
            AnyEncodable([String]()),
            AnyEncodable(rpcParameters),
        ], configuration: configuration)
    }

    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func addMetalink(_ metalink: Data, configuration: URLSessionConfiguration? = nil) async throws {
        // Unlike addTorrent, addMetalink takes no list of URIs.
        try await call(.addMetalink, params: [
            AnyEncodable(metalink.base64EncodedString()),
            AnyEncodable(rpcParameters),
        ], configuration: configuration)
    }

    /// Adds the downloads one by one, and returns the ones left to send with the reason, so that a retry adds nothing twice.
    ///
    /// A download refused by aria2 doesn't prevent the next ones from being added, but any other error does: it
    /// would be the same for all of them.
    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func add(
        _ payloads: [SharedPayload],
        configuration: URLSessionConfiguration? = nil
    ) async -> (remaining: [SharedPayload], error: Error?) {
        var remaining: [SharedPayload] = []
        var firstError: Error?
        for (index, payload) in payloads.enumerated() {
            do {
                switch payload {
                case let .uri(uri): try await addUri(uri, configuration: configuration)
                case let .torrent(data, _): try await addTorrent(data, configuration: configuration)
                case let .metalink(data, _): try await addMetalink(data, configuration: configuration)
                }
            } catch let error as Aria2RPCError {
                remaining.append(payload)
                firstError = firstError ?? error
            } catch {
                return (remaining + payloads[index...], error)
            }
        }
        return (remaining, firstError)
    }

    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func pauseAll(configuration: URLSessionConfiguration? = nil) async throws {
        try await call(.pauseAll, params: [], configuration: configuration)
    }

    /// - Parameter configuration: overrides the URL session configuration (used by tests to stub the network).
    public func unpauseAll(configuration: URLSessionConfiguration? = nil) async throws {
        try await call(.unpauseAll, params: [], configuration: configuration)
    }

    /// The speeds, and at most `limit` unfinished downloads, read in a single request.
    /// - Parameter configuration: overrides the URL session configuration, which gives up quickly by default as
    ///   widgets are given little time to load.
    public func downloadsSummary(
        limit: Int,
        configuration: URLSessionConfiguration = .shortTimeout
    ) async throws -> DownloadsSummary {
        let keys = AnyEncodable(DownloadResponse.keys)
        let response = try await client(configuration: configuration).multicall(params: [
            Aria2MulticallParams(methodName: .getGlobalStat, params: []),
            Aria2MulticallParams(methodName: .tellActive, params: [keys]),
            Aria2MulticallParams(methodName: .tellWaiting, params: [0, AnyEncodable(limit), keys]),
        ])
        let data = try Self.validate(response)
        guard let summary = try? JSONDecoder().decode(DownloadsSummaryResponse.self, from: data) else {
            throw Aria2ServerError.unexpectedResponse
        }
        return try summary.summary(limit: limit)
    }

    private struct RPCResponse: Decodable {
        struct RPCError: Decodable {
            let code: Int
            let message: String
        }

        let error: RPCError?
        let hasResult: Bool

        private enum CodingKeys: String, CodingKey {
            case error, result
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            error = try container.decodeIfPresent(RPCError.self, forKey: .error)
            hasResult = container.contains(.result)
        }
    }

    private func client(configuration: URLSessionConfiguration?) throws -> Aria2 {
        guard let port = UInt16(exactly: port), port > 0 else {
            throw Aria2ServerError.invalidPort(self.port)
        }
        // Aria2Kit force-unwraps the URL it builds from these parts: check the same string first,
        // and that it really targets the host (a host typed as "http://nas.local" would not).
        let path = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let brackets = CharacterSet(charactersIn: "[]")
        guard let url = URL(string: "\(secure ? "https" : "http")://\(host):\(port)/\(path)"),
              let urlHost = url.host(percentEncoded: false),
              urlHost.trimmingCharacters(in: brackets)
                  .caseInsensitiveCompare(host.trimmingCharacters(in: brackets)) == .orderedSame
        else {
            throw Aria2ServerError.invalidAddress
        }

        let session = configuration.map { Session(configuration: $0) } ?? .default
        // aria2 rejects a "token:" parameter when no secret is configured, so pass nil instead of "".
        return Aria2(
            ssl: secure,
            host: host,
            port: port,
            path: self.path,
            token: secret.isEmpty ? nil : secret,
            session: session
        )
    }

    private func call(_ method: Aria2Method, params: [AnyEncodable], configuration: URLSessionConfiguration?) async throws {
        _ = try Self.validate(await client(configuration: configuration).call(method: method, params: params))
    }

    /// Alamofire only reports transport failures; JSON-RPC errors and HTTP statuses are checked here.
    private static func validate(_ response: DataResponse<Data, AFError>) throws -> Data {
        let data: Data
        switch response.result {
        case let .success(body):
            data = body
        case let .failure(error):
            // Surface the system error ("Could not connect to the server.") rather than Alamofire's wrapper.
            throw error.underlyingError ?? error
        }

        // aria2 sends its errors (e.g. Unauthorized) with an HTTP 400 status, so read the body first.
        let rpcResponse = try? JSONDecoder().decode(RPCResponse.self, from: data)
        if let error = rpcResponse?.error {
            throw Aria2RPCError(code: error.code, message: error.message)
        }
        if let status = response.response?.statusCode, !(200 ..< 300).contains(status) {
            throw Aria2ServerError.httpStatus(status)
        }
        guard rpcResponse?.hasResult == true else {
            throw Aria2ServerError.unexpectedResponse
        }
        return data
    }
}
