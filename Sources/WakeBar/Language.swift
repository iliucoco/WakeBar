import Foundation

enum Language: String, CaseIterable {
    case system
    case english = "en"
    case chinese = "zh-Hans"

    static let preference = "language"
    static var selected: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: preference) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preference) }
    }

    func resolved(_ preferences: [String] = Locale.preferredLanguages) -> Language {
        guard self == .system else { return self }
        let match = Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: preferences).first
        return match == "zh-Hans" ? .chinese : .english
    }

    var label: String {
        switch self {
        case .system: tr("System default", "跟随系统")
        case .english: "English"
        case .chinese: "简体中文"
        }
    }
}

func tr(_ english: String, _ chinese: String) -> String {
    Language.selected.resolved() == .chinese ? chinese : english
}
