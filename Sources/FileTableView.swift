import AppKit
import UniformTypeIdentifiers

final class FileTableView: NSTableView {
    weak var panel: PanelView?

    override func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    override func keyDown(with event: NSEvent) {
        if panel?.handleKey(event) != true { super.keyDown(with: event) }
    }

    override func mouseDown(with event: NSEvent) {
        panel?.activate()
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        panel?.contextMenu(at: row(at: convert(event.locationInWindow, from: nil)))
    }
}

final class FileGridView: NSCollectionView {
    static let tileWidth: CGFloat = 100
    static let gap: CGFloat = 8
    weak var panel: PanelView?

    override func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    override func keyDown(with event: NSEvent) {
        if panel?.handleKey(event) != true { super.keyDown(with: event) }
    }

    private func clicked(_ event: NSEvent) -> Int? {
        indexPathForItem(at: convert(event.locationInWindow, from: nil))?.item
    }

    override func mouseDown(with event: NSEvent) {
        panel?.activate()
        if event.clickCount == 2, let row = clicked(event) { panel?.open(row); return }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? { panel?.contextMenu(at: clicked(event) ?? -1) }
}

enum FileIcons {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()

    static func image(_ file: FileEntry) -> NSImage {
        let ext = (file.name as NSString).pathExtension.lowercased()
        let app = file.isDirectory && ext == "app"
        let key = (app ? file.url.path : file.isDirectory ? ":folder" : ".\(ext)") as NSString
        if let icon = cache.object(forKey: key) { return icon }
        let type = file.isDirectory ? UTType.folder : UTType(filenameExtension: ext) ?? .data
        let icon = app ? NSWorkspace.shared.icon(forFile: file.url.path) : NSWorkspace.shared.icon(for: type)
        cache.setObject(icon, forKey: key)
        return icon
    }
}

final class FileTile: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("tile")
    private let location = NSTextField(labelWithString: "")

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: FileGridView.tileWidth, height: 76))
        view.wantsLayer = true
        view.layer?.cornerRadius = 9
        let icon = NSImageView(frame: NSRect(x: 30, y: 27, width: 40, height: 40))
        let title = NSTextField(labelWithString: "")
        title.frame = NSRect(x: 4, y: 7, width: 92, height: 16)
        title.lineBreakMode = .byTruncatingMiddle
        title.alignment = .center
        title.font = .systemFont(ofSize: 12)
        location.frame = NSRect(x: 4, y: 3, width: 92, height: 13)
        location.alignment = .center
        location.lineBreakMode = .byTruncatingHead
        location.font = .systemFont(ofSize: 10)
        location.textColor = .secondaryLabelColor
        view.addSubview(icon)
        view.addSubview(title)
        view.addSubview(location)
        imageView = icon
        textField = title
    }

    override var isSelected: Bool {
        didSet { view.layer?.backgroundColor = isSelected ? NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor : nil }
    }

    func show(_ file: FileEntry, relativeTo root: String?) {
        _ = view
        imageView?.image = FileIcons.image(file)
        imageView?.frame.origin.y = root == nil ? 27 : 33
        textField?.stringValue = file.name
        textField?.frame.origin.y = root == nil ? 7 : 16
        location.isHidden = root == nil
        location.stringValue = root.map { file.location(relativeTo: $0) } ?? ""
        view.toolTip = root == nil ? file.name : file.url.path
    }
}

final class FileCell: NSTableCellView {
    init(_ id: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        identifier = id
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        textField = label
        if id.rawValue == FileColumn.name.rawValue {
            let icon = NSImageView()
            addSubview(icon)
            imageView = icon
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let x: CGFloat = imageView == nil ? 4 : 30
        imageView?.frame = NSRect(x: 4, y: (bounds.height - 19) / 2, width: 19, height: 19)
        textField?.frame = NSRect(x: x, y: (bounds.height - 17) / 2, width: max(0, bounds.width - x - 3), height: 17)
    }
}
