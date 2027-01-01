import AppIntents
import Aria2IntegrationCore

/// The server to show, chosen when editing the widget.
struct SelectServerIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Select Server"
    static let description = IntentDescription("Chooses the aria2 server whose downloads are shown.")

    /// The first server by default, or none when the widget was added before any server.
    @Parameter(title: "Server")
    var server: ServerEntity?
}

struct ServerEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Server"
    static let defaultQuery = ServerQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(_ server: Aria2Server) {
        id = server.id
        name = server.name
    }
}

struct ServerQuery: EntityQuery {
    func entities(for identifiers: [ServerEntity.ID]) async throws -> [ServerEntity] {
        OptionsStore.servers().filter { identifiers.contains($0.id) }.map(ServerEntity.init)
    }

    func suggestedEntities() async throws -> [ServerEntity] {
        OptionsStore.servers().map(ServerEntity.init)
    }

    func defaultResult() async -> ServerEntity? {
        OptionsStore.servers().first.map(ServerEntity.init)
    }
}

/// The refresh button. The system reloads the widget once the intent is performed.
struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Downloads"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        .result()
    }
}
