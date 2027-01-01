import Foundation

/// The unfinished downloads of a server at a given time, as shown by the widget.
public struct DownloadsSummary: Equatable, Sendable {
    public struct Download: Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let isActive: Bool
        public let completedLength: Int64
        public let totalLength: Int64

        /// `nil` while aria2 does not know the size of the download.
        public var progress: Double? {
            totalLength > 0 ? min(Double(completedLength) / Double(totalLength), 1) : nil
        }

        public init(id: String, name: String, isActive: Bool, completedLength: Int64, totalLength: Int64) {
            self.id = id
            self.name = name
            self.isActive = isActive
            self.completedLength = completedLength
            self.totalLength = totalLength
        }
    }

    /// Bytes per second.
    public let downloadSpeed: Int64
    public let uploadSpeed: Int64
    public let activeCount: Int
    /// Waiting and paused downloads, which aria2 counts together.
    public let waitingCount: Int
    /// The active downloads, then the first waiting ones.
    public let downloads: [Download]

    public init(downloadSpeed: Int64, uploadSpeed: Int64, activeCount: Int, waitingCount: Int, downloads: [Download]) {
        self.downloadSpeed = downloadSpeed
        self.uploadSpeed = uploadSpeed
        self.activeCount = activeCount
        self.waitingCount = waitingCount
        self.downloads = downloads
    }
}

// MARK: - aria2 responses

/// aria2 sends its numbers as strings.
struct GlobalStatResponse: Decodable {
    let downloadSpeed: String
    let uploadSpeed: String
    let numActive: String
    let numWaiting: String
}

struct DownloadResponse: Decodable {
    struct File: Decodable {
        struct URI: Decodable {
            let uri: String
        }

        let path: String
        let uris: [URI]
    }

    struct Bittorrent: Decodable {
        struct Info: Decodable {
            let name: String
        }

        let info: Info?
    }

    /// The fields above, so that aria2 leaves out the others.
    static let keys = ["gid", "status", "completedLength", "totalLength", "files", "bittorrent"]

    let gid: String
    let status: String
    let completedLength: String
    let totalLength: String
    let files: [File]
    let bittorrent: Bittorrent?

    /// Same rules as `Task.filename` in src/domain/task.ts.
    private var name: String {
        if let name = bittorrent?.info?.name { return name }
        guard let file = files.first else { return gid }
        let location = file.path.isEmpty ? file.uris.first?.uri ?? "" : file.path
        // aria2 may run on Windows.
        return location.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? gid
    }

    var download: DownloadsSummary.Download {
        DownloadsSummary.Download(
            id: gid,
            name: name,
            isActive: status == "active",
            completedLength: Int64(completedLength) ?? 0,
            totalLength: Int64(totalLength) ?? 0
        )
    }
}

/// An entry of a `system.multicall` result: the result of the call in an array, or its error.
enum MulticallEntry<Value: Decodable>: Decodable {
    case success(Value)
    case failure(Aria2RPCError)

    private struct Failure: Decodable {
        let code: Int
        let message: String
    }

    init(from decoder: Decoder) throws {
        if let failure = try? Failure(from: decoder) {
            self = .failure(Aria2RPCError(code: failure.code, message: failure.message))
        } else {
            var container = try decoder.unkeyedContainer()
            self = .success(try container.decode(Value.self))
        }
    }

    func get() throws -> Value {
        switch self {
        case let .success(value): value
        case let .failure(error): throw error
        }
    }
}

/// The result of the calls made by `Aria2Server.downloadsSummary`, in order.
struct DownloadsSummaryResponse: Decodable {
    let stat: MulticallEntry<GlobalStatResponse>
    let active: MulticallEntry<[DownloadResponse]>
    let waiting: MulticallEntry<[DownloadResponse]>

    private enum CodingKeys: String, CodingKey {
        case result
    }

    init(from decoder: Decoder) throws {
        var result = try decoder.container(keyedBy: CodingKeys.self).nestedUnkeyedContainer(forKey: .result)
        stat = try result.decode(MulticallEntry.self)
        active = try result.decode(MulticallEntry.self)
        waiting = try result.decode(MulticallEntry.self)
    }

    func summary(limit: Int) throws -> DownloadsSummary {
        let stat = try stat.get()
        let downloads = try active.get() + waiting.get()
        return DownloadsSummary(
            downloadSpeed: Int64(stat.downloadSpeed) ?? 0,
            uploadSpeed: Int64(stat.uploadSpeed) ?? 0,
            activeCount: Int(stat.numActive) ?? 0,
            waitingCount: Int(stat.numWaiting) ?? 0,
            downloads: downloads.prefix(limit).map(\.download)
        )
    }
}
