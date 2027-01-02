import AppIntents
import Aria2IntegrationCore
import Aria2IntegrationShare
import UniformTypeIdentifiers
import WidgetKit

// The actions of the Shortcuts app. Saved shortcuts refer to the names of the intents and of their parameters:
// renaming one breaks them. Those that change something on a server require an unlocked device, as Siri answers anyone.

struct SendLinksIntent: AppIntent {
    static let title: LocalizedStringResource = "Send Links"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription(
        "Sends the links found in a text to an aria2 server, magnet links included, and returns how many were sent."
    )

    @Parameter(
        title: "Links",
        inputOptions: String.IntentInputOptions(keyboardType: .URL, capitalizationType: .none, multiline: true, autocorrect: false),
        requestValueDialog: "Which links do you want to send?",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var links: String

    /// Asked when there are several servers and none is chosen.
    @Parameter(title: "Server", optionsProvider: ServerOptionsProvider())
    var server: ServerEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$links) to \(\.$server)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let payloads = SharedPayload.payloads(inText: links)
        guard !payloads.isEmpty else { throw ShortcutError.noLinks }
        let server = try await $server.resolve()
        try await server.send(payloads)
        return .result(value: payloads.count, dialog: "Downloads sent to \(server.name): \(payloads.count)")
    }
}

struct SendFilesIntent: AppIntent {
    static let title: LocalizedStringResource = "Send Torrent or Metalink Files"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription(
        "Sends torrent and metalink files to an aria2 server, which downloads their content, and returns how many were sent."
    )

    @Parameter(
        title: "Files",
        // The identifiers of SharedPayload: the metadata of the action only accepts literals.
        supportedTypeIdentifiers: ["org.bittorrent.torrent", "org.metalinker.metalink"],
        requestValueDialog: "Which files do you want to send?",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var files: [IntentFile]

    /// Asked when there are several servers and none is chosen.
    @Parameter(title: "Server", optionsProvider: ServerOptionsProvider())
    var server: ServerEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$files) to \(\.$server)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let payloads = try files.map { file in
            guard let payload = SharedPayload(data: file.data, fileName: file.filename, typeIdentifier: file.type?.identifier) else {
                throw ShortcutError.unsupportedFile(name: file.filename)
            }
            return payload
        }
        guard !payloads.isEmpty else { throw ShortcutError.noFiles }
        let server = try await $server.resolve()
        try await server.send(payloads)
        return .result(value: payloads.count, dialog: "Downloads sent to \(server.name): \(payloads.count)")
    }
}

/// What a shortcut can test or show, e.g. to put a Mac to sleep once nothing is active.
struct DownloadsStatusEntity: TransientAppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Downloads Status"

    @Property(title: "Active Downloads")
    var activeCount: Int

    @Property(title: "Waiting Downloads")
    var waitingCount: Int

    @Property(title: "Download Speed (Bytes per Second)")
    var downloadSpeed: Int

    @Property(title: "Upload Speed (Bytes per Second)")
    var uploadSpeed: Int

    @Property(title: "Names")
    var names: [String]

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(activeCount) active, \(waitingCount) waiting")
    }

    init() {}

    init(_ summary: DownloadsSummary) {
        activeCount = summary.activeCount
        waitingCount = summary.waitingCount
        downloadSpeed = Int(summary.downloadSpeed)
        uploadSpeed = Int(summary.uploadSpeed)
        names = summary.downloads.map(\.name)
    }
}

struct GetDownloadsStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Downloads Status"
    static let description = IntentDescription(
        "Returns the number of active and waiting downloads of an aria2 server, their names and the speeds."
    )

    private static let maxNames = 100

    /// Asked when there are several servers and none is chosen.
    @Parameter(title: "Server", optionsProvider: ServerOptionsProvider())
    var server: ServerEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Get the downloads status of \(\.$server)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<DownloadsStatusEntity> & ProvidesDialog {
        let server = try await $server.resolve()
        let summary = try await ShortcutError.wrapping { try await server.downloadsSummary(limit: Self.maxNames) }
        return .result(
            value: DownloadsStatusEntity(summary),
            dialog: "\(server.name): \(summary.activeCount) active, \(summary.waitingCount) waiting, \(summary.downloadSpeed.formatted(.byteCount(style: .file))) per second"
        )
    }
}

struct PauseDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause All Downloads"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Pauses all the downloads of an aria2 server.")

    /// Asked when there are several servers and none is chosen.
    @Parameter(title: "Server", optionsProvider: ServerOptionsProvider())
    var server: ServerEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Pause all the downloads of \(\.$server)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let server = try await $server.resolve()
        try await ShortcutError.wrapping { try await server.pauseAll(configuration: .shortTimeout) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Downloads paused on \(server.name)")
    }
}

struct ResumeDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume All Downloads"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Resumes all the paused downloads of an aria2 server.")

    /// Asked when there are several servers and none is chosen.
    @Parameter(title: "Server", optionsProvider: ServerOptionsProvider())
    var server: ServerEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Resume all the downloads of \(\.$server)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let server = try await $server.resolve()
        try await ShortcutError.wrapping { try await server.unpauseAll(configuration: .shortTimeout) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Downloads resumed on \(server.name)")
    }
}

/// Ready to use in the Shortcuts app, in Spotlight and with Siri. Their phrases are translated in AppShortcuts.xcstrings.
struct Aria2Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SendLinksIntent(),
            phrases: ["Send links with \(.applicationName)"],
            shortTitle: "Send Links",
            systemImageName: "link"
        )
        AppShortcut(
            intent: GetDownloadsStatusIntent(),
            phrases: ["Get the downloads status from \(.applicationName)"],
            shortTitle: "Downloads Status",
            systemImageName: "arrow.down.circle"
        )
        AppShortcut(
            intent: PauseDownloadsIntent(),
            phrases: ["Pause downloads with \(.applicationName)"],
            shortTitle: "Pause Downloads",
            systemImageName: "pause.fill"
        )
        AppShortcut(
            intent: ResumeDownloadsIntent(),
            phrases: ["Resume downloads with \(.applicationName)"],
            shortTitle: "Resume Downloads",
            systemImageName: "play.fill"
        )
    }
}

// MARK: - Helpers

/// Unlike `ServerQuery`, has no default server when there are several: the downloads would be sent to the first one
/// without asking.
struct ServerOptionsProvider: DynamicOptionsProvider {
    func results() async throws -> [ServerEntity] {
        OptionsStore.servers().map(ServerEntity.init)
    }

    func defaultResult() async -> ServerEntity? {
        let servers = OptionsStore.servers()
        return servers.count == 1 ? servers.first.map(ServerEntity.init) : nil
    }
}

/// The system only shows the message of errors that conform to `CustomLocalizedStringResourceConvertible`.
enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case noServer
    case serverNotFound
    case noLinks
    case noFiles
    case unsupportedFile(name: String)
    case failed(message: String)
    case partlySent(count: Int, message: String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noServer: "No server configured. Add one in the extension settings in Safari."
        case .serverNotFound: "The server chosen in the shortcut no longer exists. Choose another one."
        case .noLinks: "There is no link to send."
        case .noFiles: "There is no file to send."
        case let .unsupportedFile(name): "\(name) is not a torrent or metalink file."
        case let .failed(message): "\(message)"
        case let .partlySent(count, message): "\(message) Downloads sent despite this error: \(count)."
        }
    }

    /// The system reports a local network that the app may not use as a missing connection, and cannot ask for the
    /// access while the app is in the background.
    static func message(for error: Error) -> String {
        guard (error as? URLError)?.code == .notConnectedToInternet else { return error.localizedDescription }
        return String(localized: "Could not connect to the server. Check your connection, then open Aria2 Integration and allow access to the local network.")
    }

    static func wrapping<Value>(_ operation: () async throws -> Value) async throws -> Value {
        do {
            return try await operation()
        } catch {
            throw ShortcutError.failed(message: ShortcutError.message(for: error))
        }
    }
}

private extension IntentParameter<ServerEntity?> {
    /// The chosen server, or the only one. Never another one than the chosen one, even when it has been deleted.
    func resolve() async throws -> Aria2Server {
        let servers = OptionsStore.servers()
        guard let first = servers.first else { throw ShortcutError.noServer }
        var choice = wrappedValue
        if choice == nil, servers.count > 1 {
            choice = try await requestDisambiguation(among: servers.map(ServerEntity.init), dialog: "Which server?")
        }
        guard let choice else { return first }
        guard let server = servers.first(where: { $0.id == choice.id }) else {
            throw ShortcutError.serverNotFound
        }
        return server
    }
}

private extension Aria2Server {
    func send(_ payloads: [SharedPayload]) async throws {
        let (remaining, error) = await add(payloads, configuration: .shortTimeout)
        let sentCount = payloads.count - remaining.count
        if sentCount > 0 {
            WidgetCenter.shared.reloadAllTimelines()
        }
        if let error {
            throw sentCount > 0
                ? ShortcutError.partlySent(count: sentCount, message: ShortcutError.message(for: error))
                : ShortcutError.failed(message: ShortcutError.message(for: error))
        }
    }
}
