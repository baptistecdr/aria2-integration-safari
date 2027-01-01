import Aria2IntegrationCore
import SafariServices
import WidgetKit

/// Receives `browser.runtime.sendNativeMessage` calls from the web extension (src/background/native-sync.ts).
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private static let syncOptionsMessageType = "syncOptions"

    func beginRequest(with context: NSExtensionContext) {
        let request = context.inputItems.first as? NSExtensionItem
        let message = request?.userInfo?[SFExtensionMessageKey] as? [String: Any]

        var reply: [String: Any] = ["ok": false]
        if message?["type"] as? String == Self.syncOptionsMessageType,
           let serializedOptions = message?["options"] as? String {
            let isChanged = OptionsStore.isChanged(serializedOptions: serializedOptions)
            let isSaved = OptionsStore.save(serializedOptions: serializedOptions)
            reply["ok"] = isSaved
            // The system limits how often widgets are reloaded: only when there is something new to show.
            if isSaved, isChanged {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }

        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
