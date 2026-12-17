import Foundation

enum Language: String, CaseIterable {
    case system
    case english = "en"
    case chinese = "zh-Hans"
    case japanese = "ja"

    static let preference = "language"
    static var selected: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: preference) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preference) }
    }

    func resolved(_ preferences: [String] = Locale.preferredLanguages) -> Language {
        guard self == .system else { return self }
        let supported = Self.allCases.filter { $0 != .system }.map(\.rawValue)
        let match = Bundle.preferredLocalizations(from: supported, forPreferences: preferences).first
        return match.flatMap(Language.init(rawValue:)) ?? .english
    }

    var label: String {
        switch self {
        case .system: tr("System default", "跟随系统", "システム設定に従う")
        case .english: "English"
        case .chinese: "简体中文"
        case .japanese: "日本語"
        }
    }

    func text(_ english: String, _ chinese: String, _ japanese: String) -> String {
        switch resolved() {
        case .chinese: chinese
        case .japanese: japanese
        default: english
        }
    }
}

func tr(_ english: String, _ chinese: String, _ japanese: String) -> String {
    Language.selected.text(english, chinese, japanese)
}
