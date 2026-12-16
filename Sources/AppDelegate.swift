import AppKit
import QuickLookUI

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
        let language = NSMenu(title: localized("Language"))
        let entry = app.addItem(withTitle: language.title, action: nil, keyEquivalent: "")
        entry.submenu = language
        for (option, title) in [(Language.system, localized("Use System Language")),
                                (.en, localized("English")), (.sv, localized("Swedish"))] {
            let item = language.addItem(withTitle: title, action: #selector(changeLanguage(_:)), keyEquivalent: "")
            item.representedObject = option.rawValue
            item.target = self
            item.state = Language.choice == option ? .on : .off
        }
        app.addItem(.separator())
        app.addItem(withTitle: localized("Quit %@", AppInfo.name), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let files = menu(localized("Pane"))
        if let controller {
            PanelCommand.allCases.forEach { files.addItem($0.item(controller, #selector(MainWindowController.invoke(_:)))) }
        }
        files.addItem(.separator())
        files.addItem(withTitle: localized("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = menu(localized("Edit"))
        for (title, action, key) in [(localized("Cut"), "cut:", "x"), (localized("Copy"), "copy:", "c"),
                                     (localized("Paste"), "paste:", "v"), (localized("Select All"), "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = menuBar
    }

    @objc private func changeLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let option = Language(rawValue: raw),
              option != Language.choice, let old = controller, let window = old.window else { return }
        guard !old.busy, window.attachedSheet == nil else { NSSound.beep(); return }
        Language.choice = option
        if QLPreviewPanel.sharedPreviewPanelExists() { QLPreviewPanel.shared()?.orderOut(nil) }
        about.close()
        about = AboutWindowController()
        let replacement = MainWindowController()
        replacement.window?.setFrame(window.frame, display: false)
        controller = replacement
        installMenu()
        replacement.showWindow(nil)
        replacement.window?.makeKeyAndOrderFront(nil)
        window.close()
    }

    @objc private func showAbout() {
        about.showWindow(nil)
        about.window?.makeKeyAndOrderFront(nil)
    }
}
