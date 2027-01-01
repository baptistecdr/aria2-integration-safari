import AppIntents
import SwiftUI
import WidgetKit

@main
struct Aria2WidgetBundle: WidgetBundle {
    var body: some Widget {
        DownloadsWidget()
    }
}

struct DownloadsWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Downloads", intent: SelectServerIntent.self, provider: DownloadsProvider()) { entry in
            DownloadsWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Downloads")
        .description("Follow the downloads of an aria2 server.")
        .supportedFamilies(families)
    }
}
