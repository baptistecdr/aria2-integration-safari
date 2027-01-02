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

    fileprivate init(deletedID: String) {
        id = deletedID
        name = String(localized: "Deleted Server")
    }
}

struct ServerQuery: EntityQuery {
    /// Deleted servers are kept: without them, a shortcut could not tell that a server had been chosen, and would use another.
    func entities(for identifiers: [ServerEntity.ID]) async throws -> [ServerEntity] {
        let servers = OptionsStore.servers()
        return identifiers.map { id in
            servers.first { $0.id == id }.map(ServerEntity.init) ?? ServerEntity(deletedID: id)
        }
    }

    func suggestedEntities() async throws -> [ServerEntity] {
        OptionsStore.servers().map(ServerEntity.init)
    }

    func defaultResult() async -> ServerEntity? {
        OptionsStore.servers().first.map(ServerEntity.init)
    }
}
