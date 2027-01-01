import Aria2IntegrationCore
import Aria2IntegrationShare
import WidgetKit

enum WidgetSupport {
    /// The system asks for access to the local network the first time the app uses it, and a widget cannot show that
    /// question. So the app contacts the servers itself when it is opened.
    ///
    /// The widgets are updated at once, as the app may be suspended before a server that is off times out, then each
    /// time a server answers, as access may have just been granted.
    static func refresh() {
        let servers = OptionsStore.servers()
        guard !servers.isEmpty else { return }
        WidgetCenter.shared.reloadAllTimelines()
        for server in servers {
            Task {
                guard (try? await server.downloadsSummary(limit: 1)) != nil else { return }
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}
