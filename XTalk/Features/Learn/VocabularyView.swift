import SwiftUI

// MARK: - Vocabulary
// Server-authoritative (VocabApi): collections, items, spaced review, quiz,
// stats. Mirrors Android VocabularyScreen.

@MainActor
final class VocabularyViewModel: ObservableObject {
    @Published var collections: [VocabCollection] = []
    @Published var items: [VocabItem] = []
    @Published var dueItems: [VocabItem] = []
    @Published var statsText = ""
    @Published var isLoading = false
    @Published var error: String?
    @Published var selectedCollectionId: String?

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            collections = try await APIClient.shared.request(.get, "vocab/collections")
            var query: [String: String] = [:]
            if let id = selectedCollectionId { query["collection"] = id }
            let page: PageResponse<VocabItem> = try await APIClient.shared.request(.get, "vocab/items", query: query.isEmpty ? nil : query)
            items = page.results
            dueItems = try await APIClient.shared.request(.get, "vocab/review/due")
            let stats: VocabStats = try await APIClient.shared.request(.get, "vocab/stats")
            statsText = displayText(stats.totalWords ?? stats.total)
                .isEmpty ? "" : L("Words: \(displayText(stats.totalWords ?? stats.total)) • Due for review: \(dueItems.count)")
        } catch { self.error = error.localizedDescription }
    }

    func addItem(term: String, translation: String, languageCode: String, collectionId: String?) async {
        struct Body: Encodable {
            let term: String; let languageCode: String; let translation: String?
            let kind: String; let collectionId: String?
        }
        do {
            let _: VocabItem = try await APIClient.shared.request(.post, "vocab/items",
                body: Body(term: term, languageCode: languageCode, translation: translation.isEmpty ? nil : translation, kind: "WORD", collectionId: collectionId))
            LearnProgressStore.shared.addXP(3, activity: "Saved a vocabulary word")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func deleteItem(_ item: VocabItem) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "vocab/items/\(displayText(item.id))")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func review(_ item: VocabItem, quality: Int) async {
        struct Body: Encodable { let quality: Int }
        do {
            try await APIClient.shared.requestVoid(.post, "vocab/items/\(displayText(item.id))/review", body: Body(quality: quality))
            LearnProgressStore.shared.addXP(5, activity: "Reviewed a word")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func createCollection(name: String, languageCode: String) async {
        struct Body: Encodable { let name: String; let languageCode: String }
        do {
            let _: VocabCollection = try await APIClient.shared.request(.post, "vocab/collections",
                body: Body(name: name, languageCode: languageCode))
            await load()
        } catch { self.error = error.localizedDescription }
    }
}

private struct VocabStats: Decodable {
    let totalWords: Int?
    let total: Int?
    enum CodingKeys: String, CodingKey { case totalWords, total }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalWords = try c.decodeIfPresent(Int.self, forKey: .totalWords)
        total = try c.decodeIfPresent(Int.self, forKey: .total)
    }
}

struct VocabularyView: View {
    @StateObject private var vm = VocabularyViewModel()
    @State private var showAdd = false
    @State private var showQuiz = false
    @State private var showReview = false
    @State private var term = ""
    @State private var translation = ""
    @State private var lang = "en"
    @State private var collectionName = ""

    var body: some View {
        List {
            Section {
                Text(L("Your vocabulary lives on the server — words you save here sync across devices."))
                    .font(.caption).foregroundStyle(.secondary)
                if !vm.statsText.isEmpty { Text(vm.statsText).font(.subheadline) }
                HStack {
                    Button(L("Add word")) { showAdd = true }.buttonStyle(.borderedProminent)
                    Button(L("Quiz")) { showQuiz = true }.buttonStyle(.bordered)
                    Button(L("Review due (\(vm.dueItems.count))")) { showReview = true }.buttonStyle(.bordered)
                }
            }
            Section(L("Collections")) {
                Picker(L("Collection"), selection: $vm.selectedCollectionId) {
                    Text(L("All words")).tag(nil as String?)
                    ForEach(vm.collections, id: \.id) { c in
                        Text(displayText(c.name)).tag(Optional(displayText(c.id)))
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: vm.selectedCollectionId) { Task { await vm.load() } }
                HStack {
                    TextField(L("New collection name…"), text: $collectionName)
                    Button(L("Create")) {
                        Task { await vm.createCollection(name: collectionName, languageCode: lang); collectionName = "" }
                    }.disabled(collectionName.isEmpty)
                }
            }
            Section(L("Words")) {
                if vm.isLoading { ProgressView() }
                if let error = vm.error { Text(error).foregroundStyle(.red).font(.caption) }
                if vm.items.isEmpty && !vm.isLoading {
                    Text(L("No words yet. Add your first word above.")).foregroundStyle(.secondary)
                }
                ForEach(vm.items, id: \.id) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(displayText(item.term)).fontWeight(.semibold)
                            Spacer()
                            Button { SpeechHelper.shared.speak(displayText(item.term), lang: displayText(item.languageCode).isEmpty ? "en" : displayText(item.languageCode)) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }.buttonStyle(.plain)
                        }
                        if !displayText(item.translation).isEmpty { Text(displayText(item.translation)).font(.subheadline).foregroundStyle(.secondary) }
                        if !displayText(item.definition).isEmpty { Text(displayText(item.definition)).font(.caption).foregroundStyle(.secondary) }
                        if !displayText(item.example).isEmpty { Text("“\(displayText(item.example))”").font(.caption).italic() }
                    }
                    .swipeActions {
                        Button(role: .destructive) { Task { await vm.deleteItem(item) } } label: {
                            Label(L("Delete"), systemImage: "trash")
                        }
                    }
                }
            }
            Section(L("Word of the day")) {
                if let entry = PhrasebookStore.shared.randomEntry() {
                    Text(entry.text("ar")).font(.title3).fontWeight(.semibold)
                    Text(entry.text("en")).foregroundStyle(.secondary)
                    Button { SpeechHelper.shared.speak(entry.text("ar"), lang: "ar") } label: {
                        Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                    }
                }
            }
        }
        .navigationTitle(L("Vocabulary"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField(L("Word"), text: $term)
                    TextField(L("Translation"), text: $translation)
                    Picker(L("Language"), selection: $lang) {
                        ForEach(PhrasebookStore.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                    }
                }
                .navigationTitle(L("Add word"))
                .toolbar {
                    Button(L("Cancel")) { showAdd = false }
                    Button(L("Save")) {
                        Task { await vm.addItem(term: term, translation: translation, languageCode: lang, collectionId: vm.selectedCollectionId) }
                        term = ""; translation = ""; showAdd = false
                    }.disabled(term.isEmpty)
                }
            }
        }
        .sheet(isPresented: $showQuiz) { VocabQuizSheet() }
        .sheet(isPresented: $showReview) { VocabReviewSheet(vm: vm) }
    }
}

private struct VocabQuizSheet: View {
    @State private var items: [VocabItem] = []
    @State private var index = 0
    @State private var score = 0
    @State private var feedback = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if items.isEmpty {
                    if let error { Text(error).foregroundStyle(.red) }
                    else { ProgressView(L("Loading quiz…")) }
                } else {
                    let item = items[index % items.count]
                    Text(L("What does this mean?")).font(.headline)
                    Text(displayText(item.term)).font(.largeTitle).fontWeight(.bold)
                    Button(L("Show translation")) {
                        feedback = displayText(item.translation).isEmpty ? L("No translation saved for this word.") : displayText(item.translation)
                    }.buttonStyle(.bordered)
                    if !feedback.isEmpty { Text(feedback).font(.subheadline) }
                    HStack {
                        Button(L("I knew it")) {
                            score += 1
                            LearnProgressStore.shared.addXP(5, activity: "Vocabulary quiz")
                            next()
                        }.buttonStyle(.borderedProminent)
                        Button(L("Next")) { next() }.buttonStyle(.bordered)
                    }
                    Text(L("Score: \(score)")).font(.caption)
                }
                Spacer()
            }
            .padding()
            .navigationTitle(L("Vocabulary Quiz"))
            .toolbar { Button(L("Done")) { dismiss() } }
            .task {
                do { items = try await APIClient.shared.request(.get, "vocab/quiz") }
                catch { self.error = error.localizedDescription }
            }
        }
    }
    private func next() { index += 1; feedback = "" }
}

private struct VocabReviewSheet: View {
    @ObservedObject var vm: VocabularyViewModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(vm.dueItems, id: \.id) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(displayText(item.term)).fontWeight(.semibold)
                    Text(displayText(item.translation)).foregroundStyle(.secondary)
                    HStack {
                        ForEach(0...5, id: \.self) { q in
                            Button("\(q)") { Task { await vm.review(item, quality: q) } }
                                .buttonStyle(.bordered)
                        }
                    }
                    Text(L("Rate how well you remembered it (0 = forgot, 5 = perfect).")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(L("Review Due"))
            .toolbar { Button(L("Done")) { dismiss() } }
        }
    }
}
