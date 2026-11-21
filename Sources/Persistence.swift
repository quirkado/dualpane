import Foundation

enum Persistence {
    private static let defaults = UserDefaults.standard
    private static let favoritesKey = "dubbelkommando.favorites"

    static func save(panel: Int, url: URL) {
        let key = "dubbelkommando.panel\(panel).path"
        if defaults.string(forKey: key) != url.path { defaults.set(url.path, forKey: key) }
    }

    static func load(panel: Int) -> URL? {
        defaults.string(forKey: "dubbelkommando.panel\(panel).path").map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    static var favorites: [String] {
        get { defaults.stringArray(forKey: favoritesKey) ?? [] }
        set { defaults.set(newValue, forKey: favoritesKey) }
    }

    static func mode(_ panel: Int) -> Int { defaults.object(forKey: "panel\(panel).view") as? Int ?? 2 }
    static func saveMode(_ value: Int, in panel: Int) { defaults.set(value, forKey: "panel\(panel).view") }
}
