import SwiftUI

// MARK: - Live Home
// Live streams list (GET live). "Go live" opens the start-stream form
// (title / language / unlisted / share) and then opens the stream.
// Mirrors Android LiveHomeScreen + LiveStartSheet.

@MainActor
final class LiveHomeViewModel: ObservableObject {
    @Published var streams: [LiveStream] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            let page: PageResponse<LiveStream> = try await APIClient.shared.request(.get, "live", query: ["page": "1", "limit": "20"])
            streams = page.results
        } catch { self.error = error.localizedDescription }
    }

    func createStream(title: String, languageCode: String, unlisted: Bool) async throws -> LiveStream {
        struct Body: Encodable { let title: String; let languageCode: String; let unlisted: Bool }
        return try await APIClient.shared.request(.post, "live", body: Body(title: title, languageCode: languageCode, unlisted: unlisted))
    }
}

struct LiveHomeView: View {
    @StateObject private var vm = LiveHomeViewModel()
    @State private var showGoLive = false
    @State private var title = ""
    @State private var language = "en"
    @State private var unlisted = false
    @State private var isCreating = false
    @State private var createError: String?
    @State private var createdStreamId: String?

    var body: some View {
        List {
            Section {
                Button(L("Go live")) { showGoLive = true }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
            }
            Section(L("Live now")) {
                if vm.isLoading { ProgressView() }
                if let error = vm.error {
                    Text(error).foregroundStyle(.red).font(.caption)
                }
                if vm.streams.isEmpty && !vm.isLoading {
                    ContentUnavailableView(L("Nobody is live"), systemImage: "video.slash",
                        description: Text(L("Be the first to go live!")))
                }
                ForEach(vm.streams, id: \.id) { stream in
                    NavigationLink { LiveStreamView(streamId: displayText(stream.id)) } label: {
                        LiveStreamRow(stream: stream)
                    }
                }
            }
        }
        .navigationTitle(L("Live"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .sheet(isPresented: $showGoLive) {
            NavigationStack {
                Form {
                    Section(L("Your stream")) {
                        TextField(L("Stream title"), text: $title)
                        Picker(L("Language"), selection: $language) {
                            ForEach(PhrasebookStore.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                        }
                        Toggle(L("Unlisted (not shown in the list)"), isOn: $unlisted)
                    }
                    Section {
                        Text(L("Going live connects your camera and microphone through LiveKit. The stream URL and token come from the server."))
                            .font(.caption).foregroundStyle(.secondary)
                        if let createError { Text(createError).foregroundStyle(.red).font(.caption) }
                        Button(L("Start streaming")) {
                            Task { await create() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(title.trimmingCharacters(in: .whitespaces).count < 3 || isCreating)
                    }
                }
                .navigationTitle(L("Go live"))
                .toolbar { Button(L("Cancel")) { showGoLive = false } }
                .navigationDestination(item: $createdStreamId) { id in
                    LiveStreamView(streamId: id)
                }
            }
        }
    }

    private func create() async {
        isCreating = true; createError = nil; defer { isCreating = false }
        do {
            let stream = try await vm.createStream(title: title, languageCode: language, unlisted: unlisted)
            createdStreamId = displayText(stream.id)
            showGoLive = false
            title = ""
            await vm.load()
        } catch { createError = error.localizedDescription }
    }
}

struct LiveStreamRow: View {
    let stream: LiveStream
    @ObservedObject private var socket = SocketService.shared

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.15)).frame(width: 56, height: 56)
                Image(systemName: "video.fill").foregroundStyle(.red)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(displayText(stream.title)).fontWeight(.semibold).lineLimit(2)
                HStack(spacing: 8) {
                    if !displayText(stream.languageCode).isEmpty {
                        Text(displayText(stream.languageCode).uppercased()).font(.caption).foregroundStyle(.secondary)
                    }
                    if !displayText(stream.category).isEmpty {
                        Text(displayText(stream.category)).font(.caption).foregroundStyle(.secondary)
                    }
                    let viewers = socket.liveViewers[displayText(stream.id)] ?? 0
                    if viewers > 0 {
                        Label("\(viewers)", systemImage: "eye.fill").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Text(L("LIVE")).font(.caption2).fontWeight(.bold).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 4).background(.red).clipShape(Capsule())
        }.padding(.vertical, 4)
    }
}
