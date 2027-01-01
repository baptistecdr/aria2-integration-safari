import Aria2IntegrationShare
import SwiftUI
import WidgetKit

struct DownloadsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DownloadsEntry

    var body: some View {
        switch entry.content {
        case .noServer:
            MessageView(title: Text("No server"), detail: Text("Add one in the extension settings in Safari."), date: nil)
        case let .unreachable(server):
            MessageView(title: Text("\(server) can't be reached"), detail: nil, date: entry.date)
        case let .failed(message, server):
            MessageView(title: Text(verbatim: server), detail: Text(verbatim: message), date: entry.date)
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

private struct Counts: View {
    let summary: DownloadsSummary
    /// Symbols instead of words, for when the sentence is too long: it depends on the language and on the text size.
    var isCompact = false

    private var sentence: Text {
        Text("\(summary.activeCount) active, \(summary.waitingCount) waiting")
    }

    var body: some View {
        if isCompact {
            HStack(spacing: 8) {
                Label { Text(summary.activeCount, format: .number) } icon: { Image(systemName: "play.fill") }
                Label { Text(summary.waitingCount, format: .number) } icon: { Image(systemName: "clock") }
            }
            .labelStyle(CompactLabelStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(sentence)
        } else {
            sentence
        }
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
                // As many rows as fit, which depends on the device and on the text size.
                ViewThatFits(in: .vertical) {
                    ForEach((1 ... min(summary.downloads.count, maxDownloads)).reversed(), id: \.self) { count in
                        VStack(spacing: 8) {
                            ForEach(summary.downloads.prefix(count)) { download in
                                DownloadRow(download: download)
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            ViewThatFits(in: .horizontal) {
                footer(isCompact: false)
                footer(isCompact: true)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private func footer(isCompact: Bool) -> some View {
        HStack {
            Counts(summary: summary, isCompact: isCompact)
            Speed(summary: summary)
            Spacer(minLength: 4)
            UpdatedAt(date: date)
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
            ViewThatFits(in: .horizontal) {
                Counts(summary: summary)
                Counts(summary: summary, isCompact: true)
            }
            Speed(summary: summary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif

private struct MessageView: View {
    @Environment(\.widgetFamily) private var family
    let title: Text
    let detail: Text?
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
            title
                .font(.headline)
            if let detail {
                detail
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
