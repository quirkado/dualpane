// Link with the app sources except their main.swift. Same harness for both releases.
import AppKit
import QuickLookUI
import Darwin

setbuf(stdout, nil)
UserDefaults.standard.setVolatileDomain([Language.key: "en"], forName: UserDefaults.argumentDomain)
let fm = FileManager.default, ops = FileOperations()
let test = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("TestFiles", isDirectory: true)
let many = test.appendingPathComponent("Benchmark20k", isDirectory: true)
let fixture = test.appendingPathComponent("Pass15-\(UUID().uuidString)", isDirectory: true)
try fm.createDirectory(at: fixture, withIntermediateDirectories: false)
defer { try? fm.removeItem(at: fixture) } // Only this run's private, uniquely named fixture.
try Data("Quick Look · example".utf8).write(to: fixture.appendingPathComponent("Sample.txt"))
let samples = CommandLine.arguments.contains("--single") ? 1 : 5
var results: [String: [Double]] = [:]
func timed<T>(_ label: String, _ body: () throws -> T) rethrows -> T {
    if CommandLine.arguments.contains("--trace") { print("BEGIN", label) }
    let start = DispatchTime.now().uptimeNanoseconds
    let result = try body()
    results[label, default: []].append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    return result
}
func memory(_ label: String) {
    var usage = rusage_info_v4()
    let rc = withUnsafeMutablePointer(to: &usage) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
    }
    precondition(rc == 0)
    print(String(format: "MEM %@ %.2f MiB", label, Double(usage.ri_phys_footprint) / 1048576))
}
func settle(_ condition: () -> Bool) {
    let deadline = ProcessInfo.processInfo.systemUptime + 12
    while !condition() {
        precondition(ProcessInfo.processInfo.systemUptime < deadline, "Timeout in perf fixture")
        autoreleasepool { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.003)) }
    }
}
extension NSView {
    func descendants<T: NSView>(_ type: T.Type) -> [T] {
        (self as? T).map { [$0] } ?? subviews.flatMap { $0.descendants(type) }
    }
}
func send(_ control: NSControl) { precondition(control.sendAction(control.action, to: control.target)) }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
// This executable has a separate preferences domain, never Commander's.
precondition(Bundle.main.bundleIdentifier != "se.jimmy.dubbelkommando")
Persistence.save(panel: 0, url: many)
Persistence.save(panel: 1, url: fixture)
Persistence.saveMode(2, in: 0)
Persistence.saveMode(2, in: 1)
Persistence.favorites = []
memory("idle")
let controller = timed("construct") { MainWindowController() }
let window = controller.window!
window.makeKeyAndOrderFront(nil)
let panels = window.contentView!.descendants(PanelView.self).sorted { $0.index < $1.index }
let left = panels[0], right = panels[1]
let table = left.focusView as! FileTableView, other = right.focusView as! FileTableView
let modes = left.descendants(NSSegmentedControl.self)[0], search = left.descendants(NSSearchField.self)[0]
func render() { window.contentView?.layoutSubtreeIfNeeded(); window.displayIfNeeded() }
timed("first.list.ready") { settle { table.numberOfRows == 20_000 && other.numberOfRows == 1 }; render() }
memory("list20k")
func select(_ row: Int, in view: NSTableView) { view.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
for iteration in 0..<samples {
    try autoreleasepool {
        for (query, count) in [("file 019", 100), ("", 20_000)] {
            timed(query.isEmpty ? "search.clear" : "search.100") {
                search.stringValue = query; send(search); settle { table.numberOfRows == count }; render()
            }
        }
        for column in ["size", "date", "name"] {
            timed("sort.\(column)") {
                other.sortDescriptors = [NSSortDescriptor(key: column, ascending: iteration % 2 == 0)]
            }
        }
        for mode in [0, 1, 2] {
            timed("view.\(mode)") { modes.selectedSegment = mode; send(modes); render() }
            if mode == 1 {
                let grid = left.focusView as! FileGridView
                precondition(grid.numberOfItems(inSection: 0) == 20_000)
                let far = IndexPath(item: 19_900, section: 0)
                // Match a user scroll after AppKit's deferred reload/scroll restoration completes.
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
                timed("grid.scroll") {
                    grid.scrollToItems(at: [far], scrollPosition: .centeredVertically)
                    settle {
                        render()
                        return grid.collectionViewLayout?.layoutAttributesForItem(at: far).map { grid.visibleRect.intersects($0.frame) } ?? false
                    }
                }
            } else {
                precondition(table.tableColumns[1].isHidden == (mode == 0))
                timed("list.scroll") { table.scrollRowToVisible(19900); render(); table.scrollRowToVisible(0); render() }
            }
        }
        if iteration == 0 { memory("after.grid") }
        timed("selection.20k") { table.selectAll(nil); precondition(table.numberOfSelectedRows == 20_000) }
        timed("menu.validate") { for _ in 0..<50 { for c in PanelCommand.allCases { _ = left.canPerform(c) } } }
        precondition(!left.canPerform(.rename) && left.canPerform(.trash))
        timed("preview.items") {
            let preview = QLPreviewPanel.shared()
            left.beginPreviewPanelControl(preview)
            precondition(left.numberOfPreviewItems(in: preview) == 20_000)
            for i in 0..<100 { precondition(left.previewPanel(preview, previewItemAt: i * 193)?.previewItemURL != nil) }
            left.endPreviewPanelControl(preview)
        }
        table.deselectAll(nil)
        precondition(!left.canPerform(.preview) && !left.canPerform(.trash))
        timed("search.latest") {
            for query in ["missing", "example", "file 019"] { search.stringValue = query; send(search) }
            settle { table.numberOfRows == 100 }
            search.stringValue = ""; send(search)
            settle { table.numberOfRows == 20_000 }; render()
        }
        timed("switch.panel") { controller.switchActivePanel(); controller.switchActivePanel(); render() }
        timed("resize") {
            let frame = window.frame
            window.setFrame(NSRect(x: frame.minX, y: frame.minY, width: 900, height: 480), display: true)
            render()
            precondition(abs(left.bounds.width - right.bounds.width) <= 1 && left.bounds.height > 300)
            window.setFrame(frame, display: true)
            render()
        }
        select(0, in: other)
        timed("quicklook.open.close") {
            right.perform(.preview)
            let preview = QLPreviewPanel.shared()!
            precondition(preview.isVisible)
            preview.orderOut(nil)
        }
        let star = right.descendants(NSButton.self).first { $0.toolTip == "Add Current Folder to Favorites" }!
        timed("favorites.add.open.remove") {
            send(star)
            let chip = left.descendants(NSButton.self).first { $0.toolTip == fixture.path }!
            send(chip); settle { table.numberOfRows == 1 && left.url.path == fixture.path }
            send(star)
            precondition(Persistence.favorites.isEmpty)
        }
        timed("history.back") {
            send(left.descendants(NSButton.self).first { $0.toolTip == "Back" }!)
            settle { table.numberOfRows == 20_000 }; render()
        }
        timed("history.forward") {
            send(left.descendants(NSButton.self).first { $0.toolTip == "Forward" }!)
            settle { left.url == fixture || left.url.path == fixture.path }
        }
        send(left.descendants(NSButton.self).first { $0.toolTip == "Back" }!)
        settle { table.numberOfRows == 20_000 }
        let root = fixture.appendingPathComponent("IO\(iteration)")
        let src = try timed("folder.create") { try ops.createFolder(in: fixture, named: root.lastPathComponent) }
        let file = src.appendingPathComponent("A.bin")
        try Data(repeating: 37, count: 1_048_576).write(to: file)
        let renamed = try timed("file.rename") { try ops.rename(file, to: "B.bin") }
        let dst = try ops.createFolder(in: fixture, named: "Destination\(iteration)")
        timed("copy.tree.1MiB") { precondition(ops.copy(sources: [src], to: dst) { _ in .abort }.errors.isEmpty) }
        precondition(try! Data(contentsOf: dst.appendingPathComponent("\(src.lastPathComponent)/B.bin")) == Data(contentsOf: renamed))
        for (name, choice) in [("skip", CollisionChoice.skip), ("rename", .rename), ("abort", .abort)] {
            timed("collision.\(name)") {
                let r = ops.copy(sources: [src], to: dst) { _ in choice }
                precondition(r.errors.isEmpty && r.aborted == (choice == .abort))
            }
        }
        timed("self.containment") { precondition(ops.move(sources: [src], to: src) { _ in .abort }.aborted) }
        timed("file.move") { precondition(ops.move(sources: [renamed], to: dst) { _ in .abort }.errors.isEmpty) }
        precondition(fm.fileExists(atPath: dst.appendingPathComponent("B.bin").path) && !fm.fileExists(atPath: renamed.path))
        timed("trash") { precondition(ops.trash([src]).isEmpty && !fm.fileExists(atPath: src.path)) }
        try fm.removeItem(at: dst)
    }
}
memory("final")
var model = try DirectoryListing.load(many)
for _ in 0..<samples {
    for c in [FileColumn.size, .date, .name] {
        for asc in [false, true] {
            timed("20k.sort.\(c.rawValue).\(asc ? "asc" : "desc")") {
                precondition(model.matching("", by: c, ascending: asc).count == 20_000)
            }
        }
    }
}
for (key, times) in results.sorted(by: { $0.key < $1.key }) {
    print(String(format: "TIME %@ %.3f ms (n=%d)", key, times.sorted()[times.count/2], times.count))
}
