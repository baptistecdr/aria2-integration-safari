import AppIntents

/// The server to show, chosen when editing the widget.
struct SelectServerIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Select Server"
    static let description = IntentDescription("Chooses the aria2 server whose downloads are shown.")

    /// The first server by default, or none when the widget was added before any server.
    @Parameter(title: "Server")
    var server: ServerEntity?
}

/// The refresh button. The system reloads the widget once the intent is performed.
struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Downloads"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        .result()
    }
}
