import AppKit

enum AppInfo {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "DualPane"
    static var aboutTitle: String { localized("About %@", name) }
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    static let copyright = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""
    static let windowBackground = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.12, alpha: 1) : NSColor(srgbRed: 0.932, green: 0.946, blue: 0.977, alpha: 1)
    }
}

final class AboutWindowController: NSWindowController {
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 226),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = AppInfo.aboutTitle
        window.titlebarAppearsTransparent = true
        window.backgroundColor = AppInfo.windowBackground
        window.isReleasedWhenClosed = false
        super.init(window: window)
        guard let host = window.contentView else { return }

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityLabel(localized("%@ app icon", AppInfo.name))
        let title = NSTextField(labelWithString: AppInfo.name)
        title.font = .systemFont(ofSize: 26, weight: .bold)
        let version = NSTextField(labelWithString: AppInfo.version.map { "Version \($0)" } ?? "")
        version.textColor = .secondaryLabelColor
        let copyright = NSTextField(labelWithString: AppInfo.copyright)
        copyright.textColor = .secondaryLabelColor
        copyright.font = .systemFont(ofSize: 11)

        let content = NSStackView(views: [icon, title, version, copyright])
        content.orientation = .vertical
        content.alignment = .centerX
        content.spacing = 4
        content.setCustomSpacing(9, after: icon)
        content.setCustomSpacing(19, after: version)
        content.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(content)
        NSLayoutConstraint.activate([
            content.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 90),
            icon.heightAnchor.constraint(equalToConstant: 90)
        ])
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
