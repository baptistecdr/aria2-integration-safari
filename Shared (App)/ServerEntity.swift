import AppIntents
import Aria2IntegrationCore

/// A server of the extension options, to choose in the widget settings and in the Shortcuts app.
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
