import AppKit

func fileAlert(_ title: String, _ detail: String, _ buttons: [String]) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    buttons.forEach { alert.addButton(withTitle: $0) }
    return alert
}

extension NSAlert {
    func show(on window: NSWindow?) {
        if let window { beginSheetModal(for: window) }
        else { runModal() }
    }
}

final class MainWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private var panels: [PanelView] = []
    private var activeIndex = 0
    private var active: PanelView { panels[activeIndex] }
    private(set) var busy = false

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 590),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = AppInfo.name
        window.minSize = NSSize(width: 840, height: 420)
        window.titlebarAppearsTransparent = true
        window.backgroundColor = AppInfo.windowBackground
        super.init(window: window)
        window.delegate = self
        guard let host = window.contentView else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? home
        panels = [home, downloads].enumerated().map { i, fallback in
            PanelView(index: i, url: Persistence.load(panel: i) ?? fallback)
        }
        // Size the stack from the window, never the window from intrinsic label widths.
        let split = NSStackView(views: panels)
        split.frame = host.bounds.insetBy(dx: 10, dy: 10)
        split.autoresizingMask = [.width, .height]
        split.distribution = .fillEqually
        split.alignment = .height
        split.spacing = 10
        split.translatesAutoresizingMaskIntoConstraints = true
        host.addSubview(split)
        for panel in panels {
            panel.controller = self
            panel.reload()
        }
        setActivePanel(0, focus: true)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) är inte implementerad") }

    func setActivePanel(_ index: Int, focus: Bool) {
        if index != activeIndex { active.isActive = false; activeIndex = index }
        active.isActive = true
        if focus { window?.makeFirstResponder(active.focusView) }
    }

    func switchActivePanel() { setActivePanel(1 - activeIndex, focus: true) }
    func refreshFavorites() { panels.forEach { $0.refreshFavorites() } }
    func windowDidBecomeKey(_ notification: Notification) { window?.makeFirstResponder(active.focusView) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { !busy }
    @objc func invoke(_ item: NSMenuItem) { if let action = PanelCommand(rawValue: item.tag) { active.perform(action) } }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(invoke(_:)) else { return true }
        guard let action = PanelCommand(rawValue: item.tag) else { return false }
        return active.canPerform(action)
    }

    func startTransfer(from panel: PanelView, move: Bool) {
        guard panel.canPerform(.open) else { panel.showError("Inget valt i panelen."); return }
        startTransfer(panel.selectedEntries.map(\.url), to: panels[1 - panel.index].url, move: move)
    }

    func startTransfer(_ sources: [URL], to dest: URL, move: Bool) {
        guard !busy, window?.isVisible == true else { NSSound.beep(); return }
        let parents = Set(sources.map { $0.deletingLastPathComponent() })
        let paths = parents.map(\.path).sorted()
        let source = paths.prefix(4).joined(separator: "\n") + (paths.count > 4 ? "\n… och \(paths.count - 4) fler mappar" : "")
        let verb = move ? "Flytta" : "Kopiera"
        let confirm = fileAlert("\(verb) \(sources.count) objekt?", "Från: \(source)\nTill: \(dest.path)", [verb, "Avbryt"])
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        runOperation(move ? "Flyttar…" : "Kopierar…", in: Array(parents) + [dest]) {
            let ops = FileOperations()
            let resolve: (URL) -> CollisionChoice = { dest in DispatchQueue.main.sync { self.askCollision(dest) } }
            let result = move ? ops.move(sources: sources, to: dest, resolve: resolve)
                              : ops.copy(sources: sources, to: dest, resolve: resolve)
            return (nil, result.errors)
        }
    }

    private func askCollision(_ dest: URL) -> CollisionChoice {
        let alert = fileAlert("Namn krockar",
            "”\(dest.lastPathComponent)” finns redan i \(dest.deletingLastPathComponent().path).\nBefintliga filer skrivs aldrig över.",
            ["Nytt namn", "Hoppa över", "Avbryt"])
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .rename
        case .alertSecondButtonReturn: return .skip
        default: return .abort
        }
    }

    func startNewFolder(in panel: PanelView) {
        guard !busy else { NSSound.beep(); return }
        let path = panel.url
        guard let name = askName("Ny mapp", "Namn på ny mapp i \(path.path):", "Ny mapp", "Skapa") else { return }
        runEdit("Skapar mapp…", in: path) { try FileOperations().createFolder(in: path, named: name) }
    }

    func rename(in panel: PanelView) {
        guard panel.canPerform(.rename), let item = panel.selectedEntries.first else { NSSound.beep(); return }
        guard let name = askName("Byt namn", "Nytt namn för ”\(item.name)”: \(item.url.deletingLastPathComponent().path)",
                                 item.name, "Byt namn") else { return }
        runEdit("Byter namn…", in: item.parent) { try FileOperations().rename(item.url, to: name) }
    }

    func trash(in panel: PanelView) {
        let sources = panel.selectedEntries.map(\.url)
        guard !sources.isEmpty else { NSSound.beep(); return }
        runOperation("Flyttar till papperskorgen…", in: sources.map { $0.deletingLastPathComponent() }) {
            (nil, FileOperations().trash(sources))
        }
    }

    private func askName(_ title: String, _ message: String, _ initial: String, _ button: String) -> String? {
        let alert = fileAlert(title, message, [button, "Avbryt"])
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = initial
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    private func runEdit(_ progress: String, in folder: URL, _ edit: @escaping () throws -> URL) {
        runOperation(progress, in: [folder]) {
            do { return (try edit(), []) }
            catch { return (nil, [error.localizedDescription]) }
        }
    }

    private func runOperation(_ progress: String, in folders: [URL], _ work: @escaping () -> (selection: URL?, errors: [String])) {
        guard !busy, window?.isVisible == true else { NSSound.beep(); return }
        busy = true
        window?.subtitle = progress
        let paths = Set(folders.map { $0.standardizedFileURL.path })
        DispatchQueue.global(qos: .userInitiated).async {
            let result = work()
            DispatchQueue.main.async {
                self.busy = false
                self.window?.subtitle = ""
                for panel in self.panels {
                    let root = panel.url.standardizedFileURL.path
                    let prefix = root == "/" ? "/" : root + "/"
                    if paths.contains(root) || (panel.isSearchingRecursively && paths.contains { $0.hasPrefix(prefix) }) {
                        panel.reload(select: result.selection)
                    }
                }
                if !result.errors.isEmpty {
                    var errors = Array(result.errors.prefix(10))
                    if result.errors.count > 10 { errors.append("… och \(result.errors.count - 10) fler fel.") }
                    fileAlert("Åtgärden kunde inte slutföras", errors.joined(separator: "\n"), ["OK"]).show(on: self.window)
                }
            }
        }
    }
}
