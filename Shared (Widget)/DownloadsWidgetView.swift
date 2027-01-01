import Aria2IntegrationShare
import SwiftUI
import WidgetKit

struct DownloadsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DownloadsEntry

    var body: some View {
        switch entry.content {
        case .noServer:
            MessageView(title: "No server", detail: "Add one in the extension settings in Safari.", date: nil)
        case let .unreachable(server):
            MessageView(title: "\(server) can't be reached", detail: nil, date: entry.date)
        case let .downloads(summary, server):
            switch family {
            #if os(iOS)
            case .accessoryRectangular:
                AccessoryView(summary: summary, server: server)
            #endif
            case .systemSmall:
                SmallView(summary: summary, server: server, date: entry.date)
            default:
                ListView(summary: summary, server: server, date: entry.date, maxDownloads: family == .systemLarge ? 8 : 2)
            }
        }
    }
}

private struct Header: View {
    let server: String

    var body: some View {
        HStack {
            Text(server)
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 4)
            RefreshButton()
        }
    }
}

private struct RefreshButton: View {
    var body: some View {
        Button(intent: RefreshIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.caption.bold())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel("Refresh")
    }
}

/// The system decides when widgets are refreshed, so the numbers always come with their age.
private struct UpdatedAt: View {
    let date: Date

    var body: some View {
        Text("Updated \(date, style: .time)")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

private struct Speed: View {
    let summary: DownloadsSummary

    var body: some View {
        Label("\(summary.downloadSpeed, format: .byteCount(style: .binary))/s", systemImage: "arrow.down")
            .labelStyle(CompactLabelStyle())
            .accessibilityLabel("Download speed: \(summary.downloadSpeed, format: .byteCount(style: .binary)) per second")
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon
            configuration.title
        }
    }
}

private struct SmallView: View {
    let summary: DownloadsSummary
    let server: String
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Header(server: server)
            Spacer(minLength: 0)
            Text(summary.activeCount, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            Text("active, \(summary.waitingCount) waiting")
                .font(.caption)
                .foregroundStyle(.secondary)
            Speed(summary: summary)
                .font(.caption)
            Spacer(minLength: 0)
            UpdatedAt(date: date)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ListView: View {
    let summary: DownloadsSummary
    let server: String
    let date: Date
    let maxDownloads: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Header(server: server)
            if summary.downloads.isEmpty {
                Text("No downloads in progress")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(summary.downloads.prefix(maxDownloads)) { download in
                    DownloadRow(download: download)
                }
                Spacer(minLength: 0)
            }
            HStack {
                Text("\(summary.activeCount) active, \(summary.waitingCount) waiting")
                Speed(summary: summary)
                Spacer(minLength: 4)
                UpdatedAt(date: date)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }
}

private struct DownloadRow: View {
    let download: DownloadsSummary.Download

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(download.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    // Hidden while the device is locked.
                    .privacySensitive()
                Spacer(minLength: 4)
                if let progress = download.progress {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.caption)
            ProgressView(value: download.progress ?? 0)
                .tint(download.isActive ? Color.accentColor : .secondary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

#if os(iOS)
private struct AccessoryView: View {
    let summary: DownloadsSummary
    let server: String

    var body: some View {
        VStack(alignment: .leading) {
            Text(server)
                .font(.headline)
                .widgetAccentable()
            Text("\(summary.activeCount) active, \(summary.waitingCount) waiting")
            Speed(summary: summary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

private struct MessageView: View {
    @Environment(\.widgetFamily) private var family
    let title: LocalizedStringKey
    let detail: LocalizedStringKey?
    /// When set, the widget can be refreshed.
    let date: Date?

    private var isAccessory: Bool {
        #if os(iOS)
        family == .accessoryRectangular
        #else
        false
        #endif
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.headline)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let date, !isAccessory {
                UpdatedAt(date: date)
                RefreshButton()
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
    }
}
