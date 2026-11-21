import AppKit
import QuickLookUI

/// Both file views reach their owning panel through the responder chain.
extension PanelView: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func quickLook() {
        guard canPerform(.preview), let preview = QLPreviewPanel.shared() else { return }
        if preview.isVisible { preview.orderOut(nil); return }
        window?.makeFirstResponder(focusView)
        preview.makeKeyAndOrderFront(nil)
        preview.updateController()
        preview.reloadData()
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel?) -> Bool {
        canPerform(.preview)
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel?) {
        panel?.dataSource = self
        panel?.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel?) {
        panel?.dataSource = nil
        panel?.delegate = nil
        previewSelection = nil
    }

    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, event.keyCode == 49 || event.keyCode == 99 else { return false }
        if !event.isARepeat { panel.orderOut(nil) }
        return true
    }

    private var previewEntries: [FileEntry] {
        if let previewSelection { return previewSelection }
        let entries = selectedEntries
        previewSelection = entries
        return entries
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel?) -> Int { previewEntries.count }
    func previewPanel(_ panel: QLPreviewPanel?, previewItemAt index: Int) -> QLPreviewItem? {
        let entries = previewEntries
        guard index >= 0 && index < entries.count else { return nil }
        return entries[index].url as NSURL
    }
}
