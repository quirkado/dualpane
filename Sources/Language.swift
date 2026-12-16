import Foundation

enum Language: String, CaseIterable {
    case system, en, sv
    static let key = "DualPaneLanguage"
    static var choice: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
    func resolved(_ preferences: [String]) -> Language {
        guard self == .system else { return self }
        return preferences.first.map { Locale(identifier: $0).language.languageCode?.identifier == "sv" } == true ? .sv : .en
    }
    static let swedish: Bundle? = Bundle.main.url(forResource: "sv", withExtension: "lproj").flatMap(Bundle.init(url:))
    static var translations: Bundle? {
        choice.resolved(Locale.preferredLanguages) == .sv ? swedish : nil
    }
}

func localized(_ key: String, _ arguments: CVarArg...) -> String {
    let value = Language.translations?.localizedString(forKey: key, value: key, table: nil) ?? key
    return arguments.isEmpty ? value : String(format: value, arguments: arguments)
}
