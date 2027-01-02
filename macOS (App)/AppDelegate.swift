import Cocoa

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    private var windowController: NSWindowController?

    /// The window is not shown at launch, as the system also launches the app, in the background, to run a shortcut.
    func applicationDidBecomeActive(_ notification: Notification) {
        if windowController == nil {
            windowController = NSStoryboard.main?.instantiateController(withIdentifier: "MainWindow") as? NSWindowController
            windowController?.showWindow(nil)
        }
        WidgetSupport.refresh()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

}
