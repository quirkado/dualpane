import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: MainWindowController?
    private lazy var about = AboutWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = Bundle.main.image(forResource: "DualPane") { NSApp.applicationIconImage = icon }
        controller = MainWindowController()
        installMenu()
        controller?.showWindow(nil)
        controller?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller?.busy == true ? .terminateCancel : .terminateNow
    }

    private func installMenu() {
        let menuBar = NSMenu()
        func menu(_ title: String) -> NSMenu {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: title)
            item.submenu = submenu
            menuBar.addItem(item)
            return submenu
        }

        let app = menu(AppInfo.name)
        let aboutItem = app.addItem(withTitle: AppInfo.aboutTitle, action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Avsluta \(AppInfo.name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let files = menu("Panel")
        if let controller {
            PanelCommand.allCases.forEach { files.addItem($0.item(controller, #selector(MainWindowController.invoke(_:)))) }
        }
        files.addItem(.separator())
        files.addItem(withTitle: "Stäng fönstret", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = menu("Redigera")
        for (title, action, key) in [("Klipp ut", "cut:", "x"), ("Kopiera", "copy:", "c"),
                                     ("Klistra in", "paste:", "v"), ("Markera alla", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = menuBar
    }

    @objc private func showAbout() {
        about.showWindow(nil)
        about.window?.makeKeyAndOrderFront(nil)
    }
}
