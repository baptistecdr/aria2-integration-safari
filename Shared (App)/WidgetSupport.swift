import Aria2IntegrationCore
import Aria2IntegrationShare
import WidgetKit

enum WidgetSupport {
    /// The system asks for access to the local network the first time the app uses it, and a widget cannot show that
    /// question. So the app contacts the servers itself when it is opened, then updates the widgets.
    static func refresh() {
        let servers = OptionsStore.servers()
        guard !servers.isEmpty else { return }
        Task {
            await withTaskGroup(of: Void.self) { group in
                for server in servers {
                    group.addTask { _ = try? await server.downloadsSummary(limit: 1) }
                }
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
