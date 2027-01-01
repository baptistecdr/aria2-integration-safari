import Aria2IntegrationCore
import Aria2IntegrationShare
import WidgetKit

struct DownloadsEntry: TimelineEntry {
    enum Content {
        case noServer
        case unreachable(server: String)
        /// The server answered with an error, or its settings are not valid.
        case failed(message: String, server: String)
        case downloads(DownloadsSummary, server: String)
    }

    let date: Date
    let content: Content
}

struct DownloadsProvider: AppIntentTimelineProvider {
    /// As many as the large widget can show.
    private static let maxDownloads = 8

    /// The system allows a few dozen reloads a day: they are kept for when there is something to follow.
    private static let activeRefreshInterval: TimeInterval = 15 * 60
    private static let idleRefreshInterval: TimeInterval = 60 * 60

    func placeholder(in context: Context) -> DownloadsEntry {
        .sample
    }

    func snapshot(for configuration: SelectServerIntent, in context: Context) async -> DownloadsEntry {
        context.isPreview ? .sample : await entry(for: configuration)
    }

    func timeline(for configuration: SelectServerIntent, in context: Context) async -> Timeline<DownloadsEntry> {
        let entry = await entry(for: configuration)
        var interval = Self.idleRefreshInterval
        if case let .downloads(summary, _) = entry.content, summary.activeCount > 0 {
            interval = Self.activeRefreshInterval
        }
        return Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(interval)))
    }

    private func entry(for configuration: SelectServerIntent) async -> DownloadsEntry {
        let servers = OptionsStore.servers()
        // The chosen server may have been deleted since.
        guard let server = servers.first(where: { $0.id == configuration.server?.id }) ?? servers.first else {
            return DownloadsEntry(date: .now, content: .noServer)
        }

        do {
            let summary = try await server.downloadsSummary(limit: Self.maxDownloads)
            return DownloadsEntry(date: .now, content: .downloads(summary, server: server.name))
        } catch let error where error is Aria2RPCError || error is Aria2ServerError {
            return DownloadsEntry(date: .now, content: .failed(message: error.localizedDescription, server: server.name))
        } catch {
            return DownloadsEntry(date: .now, content: .unreachable(server: server.name))
        }
    }
}

extension DownloadsEntry {
    /// Shown in the widget gallery.
    static var sample: DownloadsEntry {
        let gigabyte: Int64 = 1 << 30
        return DownloadsEntry(date: .now, content: .downloads(
            DownloadsSummary(downloadSpeed: 12 << 20, uploadSpeed: 1 << 20, activeCount: 2, waitingCount: 1, downloads: [
                .init(id: "1", name: "ubuntu-desktop.iso", isActive: true, completedLength: 4 * gigabyte, totalLength: 6 * gigabyte),
                .init(id: "2", name: "debian-netinst.iso", isActive: true, completedLength: gigabyte / 4, totalLength: gigabyte),
                .init(id: "3", name: "fedora-workstation.iso", isActive: false, completedLength: 0, totalLength: 2 * gigabyte),
            ]),
            server: "Aria2"
        ))
    }
}
