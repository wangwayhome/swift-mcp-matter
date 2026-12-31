import SwiftUI

/// Only the desktop presentation changes. Device names, Matter identifiers,
/// MCP responses and portable files keep their original values.
enum DeskLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case japanese = "ja"

    static let preferenceKey = "interfaceLanguage"

    var locale: Locale { Locale(identifier: rawValue) }

    // Always use endonyms so the menu remains usable after an accidental switch.
    var name: String {
        switch self {
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        case .japanese: return "日本語"
        }
    }

    // Typed strings compile into both the standalone executable and the app.
    // Interpolations are checked by Swift and only the selected one is evaluated.
    func text(_ english: @autoclosure () -> String, _ chinese: @autoclosure () -> String,
              _ japanese: @autoclosure () -> String) -> String {
        switch self {
        case .english: return english()
        case .simplifiedChinese: return chinese()
        case .japanese: return japanese()
        }
    }

    func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    func date(_ value: Date, date: Date.FormatStyle.DateStyle = .omitted,
              time: Date.FormatStyle.TimeStyle = .standard) -> String {
        value.formatted(Date.FormatStyle(date: date, time: time, locale: locale))
    }
}

private struct DeskLanguageKey: EnvironmentKey {
    static let defaultValue = DeskLanguage.english
}

extension EnvironmentValues {
    var deskLanguage: DeskLanguage {
        get { self[DeskLanguageKey.self] }
        set { self[DeskLanguageKey.self] = newValue }
    }
}

extension View {
    func deskLanguage(_ language: DeskLanguage) -> some View {
        environment(\.deskLanguage, language).environment(\.locale, language.locale)
    }
}

struct DeskLanguagePicker: View {
    @Binding var language: DeskLanguage

    var body: some View {
        Picker(selection: $language) {
            ForEach(DeskLanguage.allCases, id: \.self) { option in
                Text(verbatim: option.name).tag(option)
            }
        } label: {
            Label(language.languageLabel, systemImage: "globe")
        }
        .pickerStyle(.menu)
        .accessibilityLabel(language.languageLabel)
    }
}
