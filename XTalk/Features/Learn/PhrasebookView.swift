import SwiftUI

// MARK: - Phrasebook
// 104 phrases, 13 categories x 8, 7 languages, from the bundled
// phrasebook.txt (Resources). Search + TTS playback + starring.

struct PhrasebookView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var query = ""
    @State private var lang = "ar"
    @State private var selectedCategory: String?
    @State private var savedOnly = false
    @State private var refresh = false

    private var visibleCategories: [String] {
        if let selectedCategory { return [selectedCategory] }
        return store.categories
    }

    private var results: [PhrasebookEntry] {
        _ = refresh
        var list = query.isEmpty ? store.entries : store.search(query)
        if let selectedCategory { list = list.filter { $0.category == selectedCategory } }
        if savedOnly { list = list.filter { SavedPhrasesStore.savedIds.contains($0.id) } }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField(L("Search phrases…"), text: $query)
                .textFieldStyle(.roundedBorder).padding(.horizontal).padding(.top, 8)
            Picker(L("Show in"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    categoryChip(nil, label: L("All"))
                    ForEach(store.categories, id: \.self) { categoryChip($0, label: $0) }
                }.padding(.horizontal)
            }
            Toggle(L("Saved only"), isOn: $savedOnly).padding(.horizontal).padding(.vertical, 4)
            List {
                if results.isEmpty {
                    ContentUnavailableView(L("No phrases found"), systemImage: "magnifyingglass",
                        description: Text(L("Try a different search or category.")))
                }
                ForEach(visibleCategories, id: \.self) { category in
                    let inCategory = results.filter { $0.category == category }
                    if !inCategory.isEmpty {
                        Section(category) {
                            ForEach(inCategory) { entry in PhraseRowView(entry: entry, lang: lang) }
                        }
                    }
                }
            }
            .listStyle(.plain)
            Text(L("\(store.entries.count) phrases • \(store.categories.count) categories • 7 languages"))
                .font(.caption).foregroundStyle(.secondary).padding(.vertical, 6)
        }
        .navigationTitle(L("Phrasebook"))
        .onAppear { refresh.toggle() }
    }

    private func categoryChip(_ category: String?, label: String) -> some View {
        Button(label) { selectedCategory = category }
            .buttonStyle(.bordered)
            .tint(selectedCategory == category ? ThemeManager.shared.theme.primary : .gray)
    }
}
