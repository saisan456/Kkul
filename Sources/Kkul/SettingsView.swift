import SwiftUI

/// The Settings window (Command-Comma). One tab per topic, at most about
/// six. Each tab is a grouped Form that sizes to its content, so the
/// window grows to fit and shows no scroll bar it does not need.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        if tab == .dictionaries {
            DictionariesSettings()
                .warmCanvas()
                .buttonStyle(.honey)
                .frame(width: Layout.settingsWidth, height: Layout.dictionariesHeight)
        } else {
            form(tab)
        }
    }

    private func form(_ tab: SettingsTab) -> some View {
        Form {
            Group {
                switch tab {
                case .anki: AnkiSettings()
                case .cards: CardSettings()
                #if PRIVATE_COURSE
                case .grammar: GrammarSettings()
                #endif
                case .lookup: LookupSettings()
                case .appearance: AppearanceSettings()
                case .dictionaries: EmptyView()
                }
            }
            .warmFormRows()
        }
        .formStyle(.grouped)
        .warmCanvas()
        .buttonStyle(.honey)
        .fitsContent()
        .frame(width: Layout.settingsWidth)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case anki, cards, dictionaries
    #if PRIVATE_COURSE
    case grammar
    #endif
    case lookup, appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .anki: "Anki"
        case .cards: "Cards"
        case .dictionaries: "Dictionaries"
        #if PRIVATE_COURSE
        case .grammar: "Grammar"
        #endif
        case .lookup: "Lookup"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .anki: "rectangle.stack"
        case .cards: "rectangle.portrait.on.rectangle.portrait"
        case .dictionaries: DictionariesSettings.symbol
        #if PRIVATE_COURSE
        case .grammar: PageTab.grammar.symbol
        #endif
        case .lookup: "text.magnifyingglass"
        case .appearance: "paintpalette"
        }
    }
}

