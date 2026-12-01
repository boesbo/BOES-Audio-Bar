import Foundation

enum AppLanguage: String, CaseIterable {
    case english = "en"
    case spanish = "es"
    case italian = "it"

    var name: String {
        switch self {
        case .english: "English"
        case .spanish: "Español"
        case .italian: "Italiano"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    private static let preferenceKey = "AppLanguage"

    static func preferred(in defaults: UserDefaults = .standard,
                          systemLanguages: [String] = Locale.preferredLanguages) -> Self {
        if let saved = defaults.string(forKey: preferenceKey), let choice = Self(rawValue: saved) {
            return choice
        }
        for identifier in systemLanguages {
            if let code = Locale(identifier: identifier).language.languageCode?.identifier,
               let choice = Self(rawValue: code) { return choice }
        }
        return .english
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.preferenceKey)
    }

    private static let bundles: [Self: Bundle] = {
        // The installed app carries native .lproj directories. SwiftPM has a separate resource bundle.
        let resources = Bundle.main.bundleIdentifier == "com.boes.audiobar" ? Bundle.main : Bundle.module
        var bundles: [Self: Bundle] = [:]
        for language in allCases {
            if let url = resources.url(forResource: language.rawValue, withExtension: "lproj") {
                bundles[language] = Bundle(url: url)
            }
        }
        return bundles
    }()

    func text(_ source: String.LocalizationValue) -> String {
        String(localized: source, bundle: Self.bundles[self], locale: locale)
    }

    func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }
}
