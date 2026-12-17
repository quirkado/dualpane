import AppKit

enum PanelCommand: Int, CaseIterable {
    case open, preview, copy, move, rename, trash, newFolder, up, choose, switchPanel

    var title: String {
        [localized("Open"), localized("Quick Look"), localized("Copy to Other Pane…"), localized("Move to Other Pane…"),
         localized("Rename…"), localized("Move to Trash"), localized("New Folder…"), localized("Go to Parent Folder"), localized("Choose Folder…"), localized("Switch Pane")][rawValue]
    }

    func item(_ target: AnyObject, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target
        item.tag = rawValue
        return item
    }
}

private enum ViewMode: Int, CaseIterable {
    case list, grid, details
    var title: String { [localized("List"), localized("Grid"), localized("Details")][rawValue] }
    var symbol: String { ["list.bullet", "square.grid.2x2", "tablecells"][rawValue] }
}

/// Submitted and cancelled on the main thread. Discard obsolete responses and release finished snapshots.
private final class LatestJob {
    private final class Cancellation {
        private let lock = NSLock()
        private var cancelled = false
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }
        func check() -> Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    }

    private let queue = DispatchQueue(label: "DualPane.panel.job", qos: .userInitiated)
    private var revision = 0
    private var pending: DispatchWorkItem?
    private var cancellation: Cancellation?
    deinit { cancel() }
    func cancel() {
        revision += 1
        cancellation?.cancel()
        cancellation = nil
        pending?.cancel()
        pending = nil
    }
    func submit<T>(after delay: DispatchTimeInterval = .milliseconds(0), _ work: @escaping (() -> Bool) -> T,
                   then: @escaping (T) -> Void) {
        cancel()
        let token = revision
        let flag = Cancellation()
        let item = DispatchWorkItem { [weak self] in
            guard !flag.check() else { return }
            let result = autoreleasepool { work(flag.check) }
            guard !flag.check() else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == token else { return }
                self.pending = nil
                self.cancellation = nil
                then(result)
            }
        }
        pending = item
        cancellation = flag
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }
}

final class PanelView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate,
                       NSCollectionViewDataSource, NSCollectionViewDelegate, NSMenuItemValidation {
    let index: Int
    private(set) var url: URL
    weak var controller: MainWindowController?
    private let table = FileTableView()
    private lazy var grid: FileGridView = {
        let grid = FileGridView()
        let flow = NSCollectionViewFlowLayout()
        flow.itemSize = NSSize(width: FileGridView.tileWidth, height: 76)
        flow.minimumInteritemSpacing = FileGridView.gap
        flow.minimumLineSpacing = FileGridView.gap
        flow.sectionInset = NSEdgeInsets(top: 5, left: 8, bottom: 5, right: 8)
        grid.collectionViewLayout = flow
        grid.panel = self
        grid.delegate = self
        grid.dataSource = self
        grid.isSelectable = true
        grid.allowsMultipleSelection = true
        grid.backgroundColors = [.clear]
        grid.register(FileTile.self, forItemWithIdentifier: FileTile.identifier)
        grid.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        grid.setDraggingSourceOperationMask([], forLocal: false)
        return grid
    }()
    private let scroll = NSScrollView(), favoriteScroll = NSScrollView(), favorites = NSStackView()
    private let search = NSSearchField(), modes = NSSegmentedControl()
    private let breadcrumbs = NSPathControl(), pathBar = NSStackView()
    private let status = NSTextField(labelWithString: ""), folder = NSTextField(labelWithString: "")
    private let tableHeader = NSTableHeaderView()
    private lazy var star = button("star", localized("Add Current Folder to Favorites"), #selector(toggleFavorite))
    private lazy var back = button("chevron.left", localized("Back"), #selector(backward))
    private lazy var forward = button("chevron.right", localized("Forward"), #selector(forwardStep))
    private lazy var up = button("chevron.up", localized("Go to Parent Folder"), #selector(goUp))
    private var listing = DirectoryListing([])
    private var rows: [FileEntry] = []
    var previewSelection: [FileEntry]?
    private var history: [URL], historyIndex = 0
    private var mode: ViewMode
    private let loadJob = LatestJob(), searchJob = LatestJob(), sortJob = LatestJob()
    private var loadingURL: URL?
    private var watcher: DirectoryWatcher?
    private var query = ""
    private var searchListing: DirectoryListing?
    private var searchNotice: String?
    private var pendingSelection: Set<URL> = []
    var isSearchingRecursively: Bool { !query.isEmpty }
    private var rendering = false
    private var cursor: Int?
    private var gridAnchor: Int?
    private var favoritePaths: [String]?
    private var parent: URL? { url.path == "/" ? nil : url.deletingLastPathComponent() }
    var focusView: NSView { mode == .grid ? grid : table }
    var isActive = false { didSet { if oldValue != isActive { needsDisplay = true } } }
    private var isDropTarget = false { didSet { if oldValue != isDropTarget { needsDisplay = true } } }

    init(index: Int, url: URL) {
        self.index = index
        self.url = url
        history = [url]
        mode = ViewMode(rawValue: Persistence.mode(index)) ?? .details
        super.init(frame: .zero)
        setUp()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.cornerRadius = 17
        layer?.backgroundColor = (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(srgbRed: 0.971, green: 0.978, blue: 0.992, alpha: 1)).cgColor
        layer?.borderWidth = isDropTarget ? 3 : 1
        layer?.borderColor = (isDropTarget ? .controlAccentColor : isActive
            ? NSColor.controlAccentColor.withAlphaComponent(0.5) : NSColor.separatorColor.withAlphaComponent(0.3)).cgColor
        pathBar.layer?.backgroundColor = (dark ? NSColor(white: 0.19, alpha: 1) : NSColor.white.withAlphaComponent(0.65)).cgColor
        pathBar.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.25).cgColor
    }

    private func button(_ symbol: String, _ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: title) ?? NSImage(),
                         target: self, action: action)
        b.bezelStyle = .rounded
        b.toolTip = title
        b.setAccessibilityLabel(title)
        return b
    }

    private func setUp() {
        wantsLayer = true
        table.panel = self
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(openClicked)
        table.allowsMultipleSelection = true
        table.style = .plain
        table.rowHeight = 28
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .noColumnAutoresizing
        for column in FileColumn.allCases {
            let c = NSTableColumn(identifier: .init(column.rawValue))
            c.title = column.title
            c.sortDescriptorPrototype = NSSortDescriptor(key: column.rawValue, ascending: true)
            table.addTableColumn(c)
        }
        table.sortDescriptors = [NSSortDescriptor(key: FileColumn.name.rawValue, ascending: true)]

        table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        table.setDraggingSourceOperationMask([], forLocal: false)
        registerForDraggedTypes([.fileURL])
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let side = index == 0 ? localized("left") : localized("right")
        modes.segmentCount = ViewMode.allCases.count
        for m in ViewMode.allCases {
            modes.setImage(NSImage(systemSymbolName: m.symbol, accessibilityDescription: m.title), forSegment: m.rawValue)
            modes.setToolTip(m.title, forSegment: m.rawValue)
            modes.setWidth(32, forSegment: m.rawValue)
        }
        modes.setAccessibilityLabel(localized("View in the %@ pane", side))
        modes.target = self
        modes.action = #selector(selectViewMode)
        modes.trackingMode = .selectOne
        search.placeholderString = localized("Search")
        search.toolTip = localized("Search file and folder names in this folder and its subfolders")
        search.setAccessibilityLabel(localized("Search in the %@ pane", side))
        search.delegate = self
        search.sendsSearchStringImmediately = true
        search.target = self
        search.action = #selector(filterRows)
        search.setContentHuggingPriority(.defaultLow, for: .horizontal)

        favoriteScroll.documentView = favorites
        favoriteScroll.drawsBackground = false
        favoriteScroll.hasHorizontalScroller = true
        favoriteScroll.scrollerStyle = .overlay
        favoriteScroll.autohidesScrollers = true
        favoriteScroll.setContentHuggingPriority(.defaultLow, for: .horizontal)
        favorites.spacing = 4
        for label in [status, folder] {
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let choose = button("folder", localized("Choose Folder…"), #selector(chooseFolder))
        let more = button("ellipsis.circle", localized("Pane Actions"), #selector(showActions(_:)))
        let toolbar = NSStackView(views: [button("folder.badge.plus", localized("New Folder"), #selector(newFolder)), modes, search])
        let shortcuts = NSStackView(views: [star, favoriteScroll, back, forward, up, choose])
        let footer = NSStackView(views: [status, NSView(), folder, more])
        breadcrumbs.pathStyle = .standard
        breadcrumbs.isEditable = false
        breadcrumbs.backgroundColor = .clear
        breadcrumbs.target = self
        breadcrumbs.action = #selector(openBreadcrumb)
        breadcrumbs.setAccessibilityLabel(localized("Path in the %@ pane", side))
        breadcrumbs.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        breadcrumbs.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let pathMenu = button("chevron.down", localized("Show full path in the %@ pane", side), #selector(showPathMenu(_:)))
        pathMenu.isBordered = false
        pathMenu.setContentHuggingPriority(.required, for: .horizontal)
        pathBar.addArrangedSubview(breadcrumbs)
        pathBar.addArrangedSubview(pathMenu)
        pathBar.edgeInsets = NSEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)
        pathBar.spacing = 4
        pathBar.wantsLayer = true
        pathBar.layer?.cornerRadius = 9
        pathBar.layer?.borderWidth = 1
        for row in [toolbar, shortcuts, footer] { row.spacing = 6 }
        let layout = NSStackView(views: [toolbar, shortcuts, pathBar, scroll, footer])
        layout.orientation = .vertical
        layout.alignment = .width
        layout.spacing = 6
        layout.translatesAutoresizingMaskIntoConstraints = false
        addSubview(layout)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            layout.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            layout.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            layout.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9),
            search.widthAnchor.constraint(greaterThanOrEqualToConstant: 82),
            pathBar.heightAnchor.constraint(equalToConstant: 30),
            favoriteScroll.heightAnchor.constraint(equalToConstant: 27)
        ])
        for row in [toolbar, shortcuts, footer] { row.setHuggingPriority(.required, for: .vertical) }
        configureView()
        updateLocation()
    }

    override func layout() {
        super.layout()
        guard mode != .grid else { return }
        let inset: CGFloat = scroll.scrollerStyle == .overlay ? 33 : 48
        let width = max(100, bounds.width - inset)
        let details = mode == .details
        let size = min(95, width * 0.23), date = min(140, width * 0.31)
        for (column, w) in zip(table.tableColumns, [details ? width - size - date : width, size, date])
            where abs(column.width - w) >= 1 { column.width = w }
    }

    private func configureView() {
        modes.selectedSegment = mode.rawValue
        table.headerView = mode == .details ? tableHeader : nil
        table.rowHeight = mode == .list ? 23 : 30
        table.tableColumns.dropFirst().forEach { $0.isHidden = mode != .details }
        if scroll.documentView !== focusView { scroll.documentView = focusView }
        needsLayout = true
    }

    @objc private func selectViewMode() {
        guard let next = ViewMode(rawValue: modes.selectedSegment), next != mode else { return }
        let sameTable = mode != .grid && next != .grid
        let selection = selectedRows
        mode = next
        configureView()
        Persistence.saveMode(mode.rawValue, in: index)
        if !sameTable { redraw(selection) }
        if let first = selection.first { scrollTo(first) }
        activate(focus: true)
    }

    // MARK: - Navigation and favorites

    func reload(select: URL? = nil) {
        guard loadingURL == nil || loadingURL == url else { return }
        load(url, select: select)
    }

    private func navigate(_ target: URL, historyStep: Int? = nil) {
        activate(focus: true)
        if target.standardizedFileURL.path != url.standardizedFileURL.path {
            load(target, historyStep: historyStep)
        } else if let loadingURL, loadingURL.path != url.path {
            loadJob.cancel()
            self.loadingURL = nil
            updateStatus()
            refreshIfNeeded()
        }
    }

    private func refreshIfNeeded() {
        guard loadingURL == nil, watcher?.needsRead == true else { return }
        load(url, automatic: true)
    }

    private func load(_ target: URL, historyStep: Int? = nil, select: URL? = nil, automatic: Bool = false) {
        let current = target.path == url.path ? watcher : nil
        let previous = automatic ? listing.entries : nil
        current?.beginRead()
        loadingURL = target
        if !automatic { status.stringValue = localized("Reading %@…", target.lastPathComponent) }
        loadJob.submit({ _ in
            let monitor = current ?? DirectoryWatcher(target)
            let result = Result { try DirectoryListing.load(target) }
            let unchanged = previous.map { (try? result.get().entries) == $0 } ?? false
            return (monitor: monitor, listing: result, unchanged: unchanged)
        }) { [weak self] result in
            guard let self else { return }
            loadingURL = nil
            defer { refreshIfNeeded() }
            do {
                let snapshot = try result.listing.get()
                watcher = result.monitor
                watcher?.onChange = { [weak self] in self?.refreshIfNeeded() }
                if automatic {
                    guard !result.unchanged else { return }
                    listing = snapshot
                    if isSearchingRecursively { applySearch(force: true, automatic: true) }
                    else { renderRows(automatic: true) }
                    return
                }
                listing = snapshot
                let changed = url.path != target.path
                url = target
                if changed {
                    if let historyStep { historyIndex = historyStep }
                    else {
                        history.removeSubrange((historyIndex + 1)..<history.count)
                        history.append(target)
                        historyIndex += 1
                    }
                    search.stringValue = ""
                }
                updateLocation()
                Persistence.save(panel: index, url: target)
                applySearch(force: true, preserve: !changed, select: select, selectFirst: changed)
            } catch {
                updateStatus()
                if !automatic { showError(error.localizedDescription) }
            }
        }
    }

    private func updateLocation() {
        folder.stringValue = url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent
        folder.toolTip = url.path
        if breadcrumbs.url != url {
            breadcrumbs.url = url
            breadcrumbs.toolTip = url.path
        }
        back.isEnabled = historyIndex > 0
        forward.isEnabled = historyIndex + 1 < history.count
        up.isEnabled = parent != nil
        refreshFavorites()
    }

    @objc private func openBreadcrumb() {
        if let target = breadcrumbs.clickedPathItem?.url { navigate(target) }
    }

    @objc private func showPathMenu(_ sender: NSButton) {
        activate()
        let menu = NSMenu()
        for component in breadcrumbs.pathItems.reversed() {
            guard let target = component.url else { continue }
            let item = menu.addItem(withTitle: component.title, action: #selector(openPathMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = target
            item.image = component.image
            if target.path == url.path { item.state = .on }
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    }

    @objc private func openPathMenuItem(_ item: NSMenuItem) {
        if let target = item.representedObject as? URL { navigate(target) }
    }

    func refreshFavorites() {
        let paths = Persistence.favorites
        let current = paths.contains(url.standardizedFileURL.path)
        let label = current ? localized("Remove Current Folder from Favorites") : localized("Add Current Folder to Favorites")
        if star.toolTip != label {
            star.image = NSImage(systemSymbolName: current ? "star.fill" : "star", accessibilityDescription: label)
            star.contentTintColor = current ? .systemOrange : .labelColor
            star.toolTip = label
            star.setAccessibilityLabel(label)
        }
        guard paths != favoritePaths else { return }
        favoritePaths = paths
        favorites.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, path) in paths.enumerated() {
            let file = URL(fileURLWithPath: path, isDirectory: true)
            let name = file.lastPathComponent.isEmpty ? "/" : file.lastPathComponent
            let chip = NSButton(title: name, target: self, action: #selector(openFavorite(_:)))
            chip.bezelStyle = .rounded
            chip.tag = i
            chip.toolTip = path
            chip.setAccessibilityLabel(localized("Favorite %@", name))
            let menu = NSMenu()
            let remove = menu.addItem(withTitle: localized("Remove Favorite"), action: #selector(removeFavorite(_:)), keyEquivalent: "")
            remove.target = self
            remove.representedObject = path
            chip.menu = menu
            favorites.addArrangedSubview(chip)
        }
        if paths.isEmpty {
            let hint = NSTextField(labelWithString: localized("No favorites yet"))
            hint.textColor = .secondaryLabelColor
            hint.font = .systemFont(ofSize: 12)
            favorites.addArrangedSubview(hint)
        }
        favorites.setFrameSize(favorites.fittingSize)
    }

    @objc private func toggleFavorite() {
        let path = url.standardizedFileURL.path
        var paths = Persistence.favorites
        if let i = paths.firstIndex(of: path) { paths.remove(at: i) } else { paths.append(path) }
        Persistence.favorites = paths
        controller?.refreshFavorites()
    }

    @objc private func removeFavorite(_ item: NSMenuItem) {
        guard let path = item.representedObject as? String else { return }
        Persistence.favorites = Persistence.favorites.filter { $0 != path }
        controller?.refreshFavorites()
    }

    @objc private func openFavorite(_ button: NSButton) {
        let paths = favoritePaths ?? []
        if paths.indices.contains(button.tag) { navigate(URL(fileURLWithPath: paths[button.tag], isDirectory: true)) }
    }

    @objc private func backward() { historyStep(historyIndex - 1) }
    @objc private func forwardStep() { historyStep(historyIndex + 1) }
    private func historyStep(_ i: Int) { if history.indices.contains(i) { navigate(history[i], historyStep: i) } }
    @objc private func goUp() { if let parent { navigate(parent) } }

    @objc private func chooseFolder() {
        guard let window else { return }
        let chooser = NSOpenPanel()
        chooser.canChooseFiles = false
        chooser.canChooseDirectories = true
        chooser.directoryURL = url
        chooser.prompt = localized("Choose")
        chooser.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = chooser.url { self?.navigate(url) }
        }
    }

    // MARK: - Listing and selection

    func controlTextDidBeginEditing(_ notification: Notification) { activate() }
    func controlTextDidChange(_ notification: Notification) { filterRows() }
    @objc private func filterRows() { applySearch() }

    private func applySearch(force: Bool = false, preserve: Bool = true, select: URL? = nil, selectFirst: Bool = false, automatic: Bool = false) {
        let text = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard force || text != query else { return }
        let selection = preserve ? pendingSelection.union(selectedEntries.map(\.url)) : []
        pendingSelection = select.map { [$0] } ?? selection
        let wasSearching = isSearchingRecursively
        query = text
        searchJob.cancel()
        sortJob.cancel()
        searchListing = nil
        searchNotice = nil
        if !automatic && (!preserve || select != nil || wasSearching || !text.isEmpty) {
            rows = []
            redraw([])
        }
        if text.isEmpty {
            renderRows(selectFirst: selectFirst)
            return
        }

        searchJob.submit(after: .milliseconds(force ? 0 : 120), { [url] cancelled in
            Result { try DirectoryListing.search(url, query: text, cancelled: cancelled) }
        }) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let found?):
                searchListing = found.listing
                if found.skipped { searchNotice = localized("Some folders could not be read") }
            case .success(nil): return
            case .failure:
                searchListing = DirectoryListing([])
                searchNotice = localized("Could not search this folder")
            }
            renderRows(automatic: automatic)
        }
    }

    private func renderRows(selectFirst: Bool = false, automatic: Bool = false) {
        sortJob.cancel()
        guard let snapshot = isSearchingRecursively ? searchListing : listing else { return }
        let sort = table.sortDescriptors.first
        let column = FileColumn(rawValue: sort?.key ?? "") ?? .name, ascending = sort?.ascending != false
        let work: () -> (DirectoryListing, [FileEntry]) = {
            var sorted = snapshot
            let entries = sorted.matching("", by: column, ascending: ascending)
            return (sorted, entries)
        }
        let display: ((DirectoryListing, [FileEntry])) -> Void = { [weak self] result in
            guard let self else { return }
            if isSearchingRecursively { searchListing = result.0 } else { listing = result.0 }
            let selected = pendingSelection.union(selectedEntries.map(\.url))
            pendingSelection.removeAll()
            rows = result.1
            let restored = selected.isEmpty ? [] : IndexSet(rows.indices.filter { selected.contains(self.rows[$0].url) })
            redraw(restored)
            if selectFirst && !rows.isEmpty { selectRow(0) }
            else if !automatic, let first = restored.first { scrollTo(first) }
        }
        if snapshot.entries.count >= 4_000, !snapshot.isOrdered(by: column, ascending: ascending) {
            sortJob.submit({ _ in work() }, then: display)
        } else {
            display(work())
        }
    }

    private var selectedRows: IndexSet {
        mode == .grid ? IndexSet(grid.selectionIndexPaths.map(\.item)) : table.selectedRowIndexes
    }
    var selectedEntries: [FileEntry] { selectedRows.compactMap { rows.indices.contains($0) ? rows[$0] : nil } }

    private func redraw(_ selected: IndexSet) {
        rendering = true
        if mode == .grid { grid.reloadData() } else { table.reloadData() }
        setSelection(selected)
        rendering = false
        cursor = selected.last
        gridAnchor = nil
        previewSelection = nil
        updateStatus()
    }

    private func setSelection(_ selection: IndexSet) {
        if mode == .grid { grid.selectionIndexPaths = Set(selection.map { IndexPath(item: $0, section: 0) }) }
        else { table.selectRowIndexes(selection, byExtendingSelection: false) }
    }

    private func selectRow(_ row: Int) {
        setSelection(IndexSet(integer: row))
        scrollTo(row)
        cursor = row
        updateStatus()
    }

    private func scrollTo(_ row: Int) {
        if mode == .grid { grid.scrollToItems(at: [IndexPath(item: row, section: 0)], scrollPosition: .nearestVerticalEdge) }
        else { table.scrollRowToVisible(row) }
    }

    private func selectionChanged() {
        previewSelection = nil
        guard !rendering else { return }
        cursor = selectedRows.last ?? cursor
        updateStatus()
    }

    private func updateStatus() {
        guard loadingURL == nil else { return }
        let selection = selectedRows
        if isSearchingRecursively && searchListing == nil {
            status.stringValue = localized("Searching subfolders…")
            return
        }
        let count = isSearchingRecursively ? "\(rows.count) \(rows.count == 1 ? localized("result") : localized("results"))" : "\(rows.count) \(localized(rows.count == 1 ? "item" : "items"))"
        var size: Int64 = 0
        var hasFiles = false
        for i in selection where rows.indices.contains(i) && !rows[i].isDirectory {
            size += rows[i].size
            hasFiles = true
        }
        status.stringValue = "\(count)   ·   \(selection.count) \(localized("selected"))" +
            (hasFiles ? "   ·   \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))" : "") +
            (searchNotice.map { "   ·   " + $0 } ?? "")
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableViewSelectionDidChange(_ notification: Notification) { selectionChanged() }
    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange old: [NSSortDescriptor]) {
        renderRows()
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter
    }
    private static let dateFormatter = formatter("yyyy-MM-dd HH:mm"), timeFormatter = formatter("HH:mm")

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let id = column?.identifier else { return nil }
        let file = rows[row]
        let cell = table.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? FileCell(id)
        switch FileColumn(rawValue: id.rawValue) {
        case .size: cell.textField?.stringValue = file.isDirectory ? "-" : ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)
        case .date:
            let calendar = Calendar.current
            let day = calendar.isDateInToday(file.modified) ? localized("Today") : calendar.isDateInYesterday(file.modified) ? localized("Yesterday") : nil
            cell.textField?.stringValue = day.map { $0 + " " + Self.timeFormatter.string(from: file.modified) }
                ?? Self.dateFormatter.string(from: file.modified)
        default:
            if isSearchingRecursively {
                let label = NSMutableAttributedString(string: file.name)
                label.append(NSAttributedString(string: "   -   " + file.location(relativeTo: url.path),
                    attributes: [.foregroundColor: NSColor.secondaryLabelColor]))
                cell.textField?.attributedStringValue = label
            } else { cell.textField?.stringValue = file.name }
            cell.imageView?.image = FileIcons.image(file)
            cell.toolTip = isSearchingRecursively ? file.url.path : file.name
        }
        return cell
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { rows.count }
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let cell = grid.makeItem(withIdentifier: FileTile.identifier, for: indexPath) as! FileTile
        cell.show(rows[indexPath.item], relativeTo: isSearchingRecursively ? url.path : nil)
        return cell
    }
    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt items: Set<IndexPath>) { selectionChanged() }
    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt items: Set<IndexPath>) { selectionChanged() }

    // MARK: - Drag and drop

    private func dragItem(_ row: Int) -> NSPasteboardWriting? {
        rows.indices.contains(row) ? rows[row].url as NSURL : nil
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { dragItem(row) }
    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt path: IndexPath) -> NSPasteboardWriting? {
        dragItem(path.item)
    }

    private func dragSource(_ info: NSDraggingInfo) -> PanelView? {
        let view = info.draggingSource
        guard let source = (view as? FileTableView)?.panel ?? (view as? FileGridView)?.panel,
              source !== self, let controller, source.controller === controller, !controller.busy else { return nil }
        return source
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let operation: NSDragOperation = NSEvent.modifierFlags.contains(.command) ? .move : .copy
        isDropTarget = dragSource(sender) != nil && sender.draggingSourceOperationMask.contains(operation)
        return isDropTarget ? operation : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { isDropTarget = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let operation = draggingUpdated(sender)
        isDropTarget = false
        guard !operation.isEmpty, let source = dragSource(sender),
              let items = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                  options: [.urlReadingFileURLsOnly: true]) as? [NSURL], !items.isEmpty else { return false }
        let dest = url, urls = items.map { $0 as URL }, root = source.url.standardizedFileURL.path
        guard urls.allSatisfy({
            let parent = $0.deletingLastPathComponent().standardizedFileURL.path
            return parent == root || (source.isSearchingRecursively && parent.hasPrefix(root == "/" ? "/" : root + "/"))
        }) else { return false }
        DispatchQueue.main.async { [weak controller] in
            controller?.startTransfer(urls, to: dest, move: operation == .move)
        }
        return true
    }

    // MARK: - Commands

    func activate(focus: Bool = false) { controller?.setActivePanel(index, focus: focus) }
    @objc private func newFolder() { perform(.newFolder) }
    @objc private func openClicked() { open(table.clickedRow) }
    func open(_ row: Int) {
        guard rows.indices.contains(row) else { return }
        let file = rows[row]
        if file.isDirectory { navigate(file.url) } else { NSWorkspace.shared.open(file.url) }
    }

    func perform(_ command: PanelCommand) {
        activate(focus: true)
        switch command {
        case .open: open(selectedRows.last ?? -1)
        case .preview: quickLook()
        case .copy, .move: controller?.startTransfer(from: self, move: command == .move)
        case .rename: controller?.rename(in: self)
        case .trash: controller?.trash(in: self)
        case .newFolder: controller?.startNewFolder(in: self)
        case .up: goUp()
        case .choose: chooseFolder()
        case .switchPanel: controller?.switchActivePanel()
        }
    }

    func handleKey(_ event: NSEvent) -> Bool {
        let key = event.keyCode
        if key == 126 && event.modifierFlags.contains(.command) { perform(.up); return true }
        if (key == 51 || key == 117) && event.modifierFlags.contains(.command) {
            if !event.isARepeat { perform(.trash) }
            return true
        }
        switch key {
        case 48: perform(.switchPanel)
        case 123...124 where mode != .grid: perform(.switchPanel)
        case 36, 76: perform(.open)
        case 49 where event.modifierFlags.intersection([.shift, .control, .command, .option]).isEmpty, 99:
            if !event.isARepeat { perform(.preview) }
        case 96: perform(.copy)
        case 97: perform(.move)
        case 98: perform(.newFolder)
        case 120: if !event.isARepeat { perform(.rename) }
        case 49 where event.modifierFlags.contains(.shift):
            guard let cursor, rows.indices.contains(cursor) else { return true }
            var selected = selectedRows
            if selected.contains(cursor) { selected.remove(cursor) } else { selected.insert(cursor) }
            setSelection(selected)
            updateStatus()
        case 123...126 where mode == .grid:
            guard !rows.isEmpty else { return true }
            let columns = max(1, Int((scroll.contentSize.width - 16 + FileGridView.gap) / (FileGridView.tileWidth + FileGridView.gap)))
            let current = cursor ?? 0
            let delta = key == 123 ? -1 : key == 124 ? 1 : key == 125 ? columns : -columns
            let next = max(0, min(rows.count - 1, cursor == nil ? 0 : current + delta))
            if event.modifierFlags.contains(.shift) {
                let anchor = gridAnchor ?? current
                gridAnchor = anchor
                setSelection(IndexSet(integersIn: min(anchor, next)...max(anchor, next)))
            } else {
                gridAnchor = nil
                setSelection(IndexSet(integer: next))
            }
            cursor = next
            scrollTo(next)
            updateStatus()
        default: return false
        }
        return true
    }

    private func actionMenu() -> NSMenu {
        let menu = NSMenu()
        for command in PanelCommand.allCases where command != .switchPanel {
            menu.addItem(command.item(self, #selector(invoke(_:))))
        }
        return menu
    }

    @objc private func showActions(_ sender: NSButton) {
        activate(focus: true)
        actionMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
    }

    func contextMenu(at row: Int) -> NSMenu {
        activate(focus: true)
        if rows.indices.contains(row) && !selectedRows.contains(row) { selectRow(row) }
        return actionMenu()
    }

    @objc private func invoke(_ item: NSMenuItem) { if let command = PanelCommand(rawValue: item.tag) { perform(command) } }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(invoke(_:)) else { return true }
        return PanelCommand(rawValue: item.tag).map(canPerform) ?? false
    }

    func canPerform(_ command: PanelCommand) -> Bool {
        let ready = controller?.busy != true
        let count = mode == .grid ? grid.selectionIndexPaths.count : table.numberOfSelectedRows
        switch command {
        case .open, .preview: return count != 0
        case .copy, .move, .trash: return ready && count != 0
        case .rename: return ready && count == 1
        case .newFolder: return ready
        case .up: return parent != nil
        default: return true
        }
    }

    func showError(_ message: String) { fileAlert(localized("Error"), message, ["OK"]).show(on: window) }
}
