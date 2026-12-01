import Foundation
import Testing
@testable import BOESAudioBar

struct AppLanguageTests {
    @Test func initialLanguageAndSavedChoice() throws {
        let suite = "BOESAudioBarTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(AppLanguage.allCases.map(\.name) == ["English", "Español", "Italiano"])
        #expect(AppLanguage.preferred(in: defaults, systemLanguages: ["fr-CA", "es-MX", "it"]) == .spanish)
        #expect(AppLanguage.preferred(in: defaults, systemLanguages: ["it_CH"]) == .italian)
        #expect(AppLanguage.preferred(in: defaults, systemLanguages: ["de-DE"]) == .english)
        defaults.set("unknown", forKey: "AppLanguage")
        #expect(AppLanguage.preferred(in: defaults, systemLanguages: ["es-ES"]) == .spanish)
        AppLanguage.italian.save(in: defaults)
        let reopened = try #require(UserDefaults(suiteName: suite))
        #expect(AppLanguage.preferred(in: reopened, systemLanguages: ["en-US"]) == .italian)
    }

    @Test func eachLanguageResolvesItsOwnLabelsAndInterpolatedText() {
        let name = "BOES Audio Bar"
        let version = "1.2 (3)"
        #expect(AppLanguage.english.text("Output") == "Output")
        #expect(AppLanguage.spanish.text("Output") == "Salida")
        #expect(AppLanguage.italian.text("Output") == "Uscita")
        #expect(AppLanguage.spanish.text("Open \(name)") == "Abrir BOES Audio Bar")
        #expect(AppLanguage.italian.text("Version \(version)") == "Versione 1.2 (3)")
        #expect(AppLanguage.spanish.text("Muted") == "Sonido silenciado")
    }

    @Test func translationsContainTheSameKeysAndPlaceholders() throws {
        func table(_ language: AppLanguage) throws -> [String: String] {
            let directory = try #require(Bundle.module.url(forResource: language.rawValue, withExtension: "lproj"))
            let data = try Data(contentsOf: directory.appendingPathComponent("Localizable.strings"))
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
            return try #require(plist as? [String: String])
        }

        let base = try table(.english)
        #expect(!base.isEmpty)
        for language in AppLanguage.allCases {
            let translated = try table(language)
            #expect(Set(translated.keys) == Set(base.keys))
            for (key, value) in translated {
                #expect(!value.isEmpty)
                #expect(value.components(separatedBy: "%@").count == key.components(separatedBy: "%@").count)
            }
        }
    }
}
