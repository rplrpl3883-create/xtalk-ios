import SwiftUI

// MARK: - X Talk Xclusive
// Features HelloTalk does not have. Mostly local UI + server data where the
// backend has it; sub-features with no server endpoint are implemented fully
// on-device and labelled "on-device" in-app.

struct XclusiveView: View {
    @State private var section: XclusiveSection? = nil

    enum XclusiveSection: String, Identifiable {
        case voicePartner, accent, quests, survival, teams, dating, studyPlan, speakCorrect, buddy
        var id: String { rawValue }
    }

    let sections: [(section: XclusiveSection, title: String, icon: String, subtitle: String)] = [
        (.voicePartner, "AI Voice Partner", "mic.fill", "Talk and get a pronunciation score"),
        (.accent, "Accent Coach", "waveform", "Tricky sounds with tips"),
        (.quests, "Cultural Quests & City Tours", "map.fill", "Explore cultures, earn stamps"),
        (.survival, "Survival Phrases", "lifepreserver.fill", "Offline essentials"),
        (.teams, "Team Challenges", "person.3.fill", "Compete with a team"),
        (.dating, "Tandem Speed Dating", "heart.fill", "3-minute language rounds"),
        (.studyPlan, "My AI Study Plan", "list.clipboard.fill", "Built from your mistakes"),
        (.speakCorrect, "Speak & Correct", "checkmark.bubble.fill", "Say it, get it corrected"),
        (.buddy, "Language Buddy", "person.fill.checkmark", "Daily check-in streak")
    ]

    var body: some View {
        List {
            Section {
                Text(L("Xclusive features are built on-device where the server has no endpoint for them — each card says whether it uses the server or runs on-device."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(sections, id: \.section) { item in
                Button { section = item.section } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.icon).font(.title2)
                            .foregroundStyle(ThemeManager.shared.theme.primary)
                            .frame(width: 44, height: 44)
                            .background(ThemeManager.shared.theme.surfaceHigh).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(item.title)).fontWeight(.semibold)
                            Text(L(item.subtitle)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(L("X Talk Xclusive"))
        .sheet(item: $section) { section in
            NavigationStack {
                xclusiveView(for: section)
                    .toolbar { Button(L("Close")) { self.section = nil } }
            }
        }
    }

    @ViewBuilder
    private func xclusiveView(for section: XclusiveSection) -> some View {
        switch section {
        case .voicePartner: AiVoicePartnerView()
        case .accent: AccentCoachView()
        case .quests: CulturalQuestsView()
        case .survival: SurvivalPhrasesView()
        case .teams: TeamChallengesView()
        case .dating: TandemSpeedDatingView()
        case .studyPlan: AiStudyPlanView()
        case .speakCorrect: SpeakAndCorrectView()
        case .buddy: LanguageBuddyView()
        }
    }
}

// MARK: - AI Voice Partner (pronunciation score)

private struct AiVoicePartnerView: View {
    @StateObject private var recognizer = SpeechRecognizer()
    @State private var target = "Hello, how are you today?"
    @State private var score: Int?
    @State private var message = ""
    @State private var lang = "en"
    @State private var isScoring = false

    var body: some View {
        VStack(spacing: 16) {
            Text(L("On-device")).font(.caption).foregroundStyle(.secondary)
            Text(L("Say this:")).font(.headline)
            Text(target).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center).padding()
            Button { SpeechHelper.shared.speak(target, lang: lang) } label: {
                Label(L("Hear it"), systemImage: "speaker.wave.2.fill")
            }.buttonStyle(.bordered)
            Picker(L("Language"), selection: $lang) {
                Text("English").tag("en"); Text("العربية").tag("ar")
            }.pickerStyle(.segmented).padding(.horizontal)
            Button(recognizer.isRecording ? L("Stop & score me") : L("Record myself")) {
                Task {
                    if recognizer.isRecording {
                        recognizer.stop()
                        await scoreAttempt()
                    } else {
                        let ok = await recognizer.requestAuthorization()
                        if ok { recognizer.start(locale: SpeechHelper.shared.locale(for: lang)) }
                        else { message = L("Speech recognition permission was not granted.") }
                    }
                }
            }.buttonStyle(.borderedProminent)
            if !recognizer.transcript.isEmpty {
                Text(L("Heard: “\(recognizer.transcript)”")).font(.subheadline)
            }
            if let score {
                Text(L("Pronunciation score: \(score)/100")).font(.title3).fontWeight(.bold)
                    .foregroundStyle(score >= 70 ? .green : .orange)
            }
            if isScoring { ProgressView() }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            Button(L("New phrase")) {
                target = PhrasebookStore.shared.randomEntry()?.text("en") ?? target
                score = nil; message = ""
            }.buttonStyle(.bordered)
            Spacer()
        }
        .padding()
        .navigationTitle(L("AI Voice Partner"))
        .onDisappear { recognizer.stop() }
    }

    private func scoreAttempt() async {
        isScoring = true; defer { isScoring = false }
        let heard = recognizer.transcript.lowercased()
        let expected = target.lowercased()
        // Word-overlap score, computed on-device from what was actually heard.
        let expectedWords = Set(expected.split(separator: " ").map(String.init))
        let heardWords = Set(heard.split(separator: " ").map(String.init))
        guard !expectedWords.isEmpty else { return }
        let overlap = expectedWords.intersection(heardWords).count
        score = Int(Double(overlap) / Double(expectedWords.count) * 100)
        if let score, score >= 70 {
            LearnProgressStore.shared.addXP(10, activity: "AI voice partner — good pronunciation")
        }
        message = heard.isEmpty
            ? L("Nothing was heard. Try again in a quieter place, or check microphone permission.")
            : L("Score is based on the words the recognizer actually heard.")
    }
}

// MARK: - Accent Coach

private struct AccentCoachView: View {
    let sounds: [(sound: String, tip: String, example: String)] = [
        ("th /ð/ vs /θ/", "Put your tongue gently between your teeth and blow air out.", "Think, this, that"),
        ("r vs l", "For “r”, curl the tongue back without touching the roof. For “l”, touch the ridge behind your teeth.", "Right, light, really"),
        ("p vs b", "“p” has a puff of air; “b” vibrates your throat.", "Pat, bat, pin, bin"),
        ("Arabic ع (ayn)", "A deep sound from the throat — practice with “عربي”.", "عربي، علم، عمل"),
        ("Arabic ح (haa)", "A breathy “h” from deep in the throat.", "حب، حياة، حر")
    ]
    var body: some View {
        List(sounds, id: \.sound) { item in
            VStack(alignment: .leading, spacing: 6) {
                Text(item.sound).fontWeight(.semibold)
                Text(item.tip).font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Text(item.example).font(.subheadline).italic()
                    Spacer()
                    Button { SpeechHelper.shared.speak(item.example, lang: "en") } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }.buttonStyle(.plain)
                }
            }.padding(.vertical, 4)
        }
        .navigationTitle(L("Accent Coach"))
    }
}

// MARK: - Cultural Quests + City Tours

private struct CulturalQuestsView: View {
    struct Quest: Identifiable { let id: String; let title: String; let detail: String; let xp: Int }
    let quests: [Quest] = [
        .init(id: "q1", title: "Learn 5 greetings", detail: "Say hello in 5 different languages (Hello Board).", xp: 10),
        .init(id: "q2", title: "City stamp: Cairo", detail: "Collect the Cairo stamp in City Tours.", xp: 10),
        .init(id: "q3", title: "Try a tongue twister", detail: "Practice one tongue twister out loud.", xp: 5),
        .init(id: "q4", title: "Read a dialogue", detail: "Practice the French “Asking the way” dialogue.", xp: 5)
    ]
    @State private var done: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "xclusive_quests") ?? [])
    var body: some View {
        List(quests) { quest in
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(quest.title).fontWeight(.semibold)
                    Text(quest.detail).font(.caption).foregroundStyle(.secondary)
                    Text(L("+\(quest.xp) XP")).font(.caption).foregroundStyle(.orange)
                }
                Spacer()
                Button(done.contains(quest.id) ? L("Done ✓") : L("Complete")) {
                    if !done.contains(quest.id) {
                        done.insert(quest.id)
                        UserDefaults.standard.set(Array(done), forKey: "xclusive_quests")
                        LearnProgressStore.shared.addXP(quest.xp, activity: "Cultural quest: \(quest.title)")
                    }
                }.buttonStyle(.bordered)
            }
        }
        .navigationTitle(L("Cultural Quests"))
        .toolbar {
            NavigationLink(L("City Tours")) { CityToursView() }
        }
    }
}

// MARK: - Survival Phrases (offline, from the phrasebook)

private struct SurvivalPhrasesView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "ar"
    var body: some View {
        VStack {
            Text(L("Offline — these phrases work with no connection.")).font(.caption).foregroundStyle(.secondary)
            Picker(L("Language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            List {
                ForEach(store.entries(for: "Emergency") + store.entries(for: "Travel")) { entry in
                    PhraseRowView(entry: entry, lang: lang)
                }
            }
        }
        .navigationTitle(L("Survival Phrases"))
    }
}

// MARK: - Team Challenges

private struct TeamChallengesView: View {
    struct Team: Identifiable { let id: String; let name: String; let members: Int; let xp: Int }
    let teams: [Team] = [
        .init(id: "t1", name: "Desert Foxes", members: 12, xp: 1240),
        .init(id: "t2", name: "Polyglot Owls", members: 9, xp: 980),
        .init(id: "t3", name: "Cairo Speakers", members: 15, xp: 1510)
    ]
    @State private var myTeam: String? = UserDefaults.standard.string(forKey: "xclusive_team")
    var body: some View {
        List {
            Section {
                Text(L("On-device — teams are local for now; there is no server team endpoint yet.")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(teams) { team in
                HStack {
                    VStack(alignment: .leading) {
                        Text(team.name).fontWeight(.semibold)
                        Text(L("\(team.members) members • \(team.xp) XP this week")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(myTeam == team.id ? L("Joined ✓") : L("Join team")) {
                        myTeam = team.id
                        UserDefaults.standard.set(team.id, forKey: "xclusive_team")
                        LearnProgressStore.shared.addXP(5, activity: "Joined team \(team.name)")
                    }.buttonStyle(.bordered)
                }
            }
            if let myTeam, let team = teams.first(where: { $0.id == myTeam }) {
                Section(L("Your team challenge")) {
                    Text(L("Team \(team.name): earn 500 XP together this week. Your XP counts automatically."))
                    Text(L("Your total XP: \(LearnProgressStore.shared.xpTotal)")).font(.subheadline)
                }
            }
        }
        .navigationTitle(L("Team Challenges"))
    }
}

// MARK: - Tandem Speed Dating (3-minute rounds, demo partners)

private struct TandemSpeedDatingView: View {
    struct DemoPartner: Identifiable { let id: String; let name: String; let language: String; let country: String }
    let partners: [DemoPartner] = [
        .init(id: "demo-sofia", name: "Sofia", language: "Spanish", country: "ES"),
        .init(id: "demo-ahmed", name: "Ahmed", language: "Arabic", country: "EG"),
        .init(id: "demo-emma", name: "Emma", language: "English", country: "GB"),
        .init(id: "demo-yuki", name: "Yuki", language: "Japanese", country: "JP"),
        .init(id: "demo-luca", name: "Luca", language: "Italian", country: "IT")
    ]
    @StateObject private var timer = CountdownTimer(seconds: 180)
    @State private var index = 0
    @State private var active = false
    @State private var liked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "xclusive_dating_likes") ?? [])

    var body: some View {
        VStack(spacing: 16) {
            Text(L("3-minute rounds with demo partners. These are demo partners from the app — not real users.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            if !active {
                List(partners) { p in
                    HStack {
                        Text(p.name).fontWeight(.semibold)
                        Text("• \(p.language)").foregroundStyle(.secondary)
                        Spacer()
                        Button(L("Start round")) { index = partners.firstIndex(where: { $0.id == p.id }) ?? 0; startRound() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                let p = partners[index % partners.count]
                Text(p.name).font(.largeTitle).fontWeight(.bold)
                Text(L("Speaks \(p.language)")).font(.subheadline).foregroundStyle(.secondary)
                Text(CountdownTimer.formatted(timer.remaining)).font(.system(size: 56, weight: .bold, design: .monospaced))
                Text(L("Talk about: What is your favorite food?")).font(.headline).padding()
                HStack {
                    Button(L("Like ❤️")) {
                        liked.insert(p.id)
                        UserDefaults.standard.set(Array(liked), forKey: "xclusive_dating_likes")
                        LearnProgressStore.shared.addXP(5, activity: "Speed dating round")
                    }.buttonStyle(.borderedProminent)
                    Button(L("Next partner")) { index += 1; startRound() }.buttonStyle(.bordered)
                    Button(L("End")) { active = false; timer.pause() }.buttonStyle(.bordered)
                }
            }
            Spacer()
        }
        .navigationTitle(L("Tandem Speed Dating"))
        .onAppear {
            timer.onFinish = { active = false }
        }
    }
    private func startRound() {
        active = true
        timer.reset(seconds: 180); timer.start()
    }
}

// MARK: - My AI Study Plan (from corrected mistakes)

private struct AiStudyPlanView: View {
    @State private var plan = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var savedPlan = UserDefaults.standard.string(forKey: "xclusive_ai_study_plan") ?? ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Your plan is built from the mistakes you logged in Learn → My Mistakes, plus the AI tutor."))
                    .font(.caption).foregroundStyle(.secondary)
                if !savedPlan.isEmpty {
                    Text(L("Saved plan")).font(.headline)
                    Text(savedPlan).font(.body)
                }
                if isLoading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red).font(.caption) }
                Button(L("Generate my study plan")) {
                    Task { await generate() }
                }.buttonStyle(.borderedProminent)
                if !plan.isEmpty && plan != savedPlan {
                    Text(plan).font(.body)
                    Button(L("Save this plan")) {
                        savedPlan = plan
                        UserDefaults.standard.set(plan, forKey: "xclusive_ai_study_plan")
                    }.buttonStyle(.bordered)
                }
                NavigationLink(L("Review my mistakes")) { MistakesView() }
            }.padding()
        }
        .navigationTitle(L("My AI Study Plan"))
    }

    private func generate() async {
        isLoading = true; error = nil; defer { isLoading = false }
        // Mistakes are stored on-device (learn_mistakes); read them directly.
        struct Mistake: Decodable { let wrong: String; let correct: String }
        let mistakes: [Mistake] = {
            guard let data = UserDefaults.standard.data(forKey: "learn_mistakes"),
                  let decoded = try? JSONDecoder().decode([Mistake].self, from: data) else { return [] }
            return decoded
        }()
        let summary = mistakes.isEmpty
            ? "No mistakes logged yet."
            : mistakes.prefix(5).map { "I said “\($0.wrong)” — correct: “\($0.correct)”" }.joined(separator: "\n")
        do {
            plan = try await AIService.tutor(
                history: [AITutorMessage(role: .user, text: "Make me a short 7-day study plan based on these mistakes:\n\(summary)")],
                language: "en", level: "B1", explainIn: "en")
        } catch {
            self.error = error.localizedDescription
            plan = L("AI plan unavailable — study your logged mistakes instead:\n\(summary)")
        }
    }
}

// MARK: - Speak & Correct

private struct SpeakAndCorrectView: View {
    @StateObject private var recognizer = SpeechRecognizer()
    @State private var lang = "en"
    @State private var correction = ""
    @State private var isCorrecting = false
    @State private var typed = ""
    @State private var error: String?

    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Language"), selection: $lang) {
                Text("English").tag("en"); Text("العربية").tag("ar")
            }.pickerStyle(.segmented).padding(.horizontal)
            Button(recognizer.isRecording ? L("Stop recording") : L("Speak a sentence")) {
                Task {
                    if recognizer.isRecording { recognizer.stop(); await correct(recognizer.transcript) }
                    else {
                        let ok = await recognizer.requestAuthorization()
                        if ok { recognizer.start(locale: SpeechHelper.shared.locale(for: lang)) }
                        else { error = L("Speech recognition permission was not granted. Type instead.") }
                    }
                }
            }.buttonStyle(.borderedProminent)
            if !recognizer.transcript.isEmpty {
                Text(L("You said: “\(recognizer.transcript)”")).font(.subheadline)
            }
            TextField(L("Or type a sentence…"), text: $typed).textFieldStyle(.roundedBorder).padding(.horizontal)
            Button(L("Correct my sentence")) { Task { await correct(typed) } }
                .buttonStyle(.bordered).disabled(typed.isEmpty || isCorrecting)
            if isCorrecting { ProgressView() }
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
            if !correction.isEmpty {
                Text(correction).font(.body).padding().background(ThemeManager.shared.theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12)).padding(.horizontal)
            }
            Spacer()
        }
        .padding(.top)
        .navigationTitle(L("Speak & Correct"))
        .onDisappear { recognizer.stop() }
    }

    private func correct(_ text: String) async {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isCorrecting = true; error = nil; defer { isCorrecting = false }
        do {
            let res = try await AIService.correct(text: text, language: lang, explainIn: "en")
            correction = L("Corrected: \(displayText(res.corrected)) (score \(displayInt(res.score))/100)")
            LearnProgressStore.shared.addXP(5, activity: "Speak & correct")
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Language Buddy (daily check-in streak)

private struct LanguageBuddyView: View {
    @State private var streak = UserDefaults.standard.integer(forKey: "xclusive_buddy_streak")
    @State private var lastCheckIn = UserDefaults.standard.string(forKey: "xclusive_buddy_last") ?? ""
    @State private var message = ""
    @State private var todayDone: Bool = {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        return UserDefaults.standard.string(forKey: "xclusive_buddy_last") == f.string(from: Date())
    }()

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.fill.checkmark").font(.system(size: 56))
                .foregroundStyle(ThemeManager.shared.theme.primary)
            Text(L("Your language buddy checks in with you every day.")).font(.headline).multilineTextAlignment(.center)
            Text(L("Streak: \(streak) days")).font(.title2).fontWeight(.bold)
            if todayDone {
                Text(L("Checked in today — see you tomorrow!")).foregroundStyle(.green)
            } else {
                Button(L("Check in today")) {
                    let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
                    let today = f.string(from: Date())
                    let cal = Calendar.current
                    let df = DateFormatter(); df.dateFormat = "yyyyMMdd"
                    if let last = df.date(from: lastCheckIn),
                       cal.dateComponents([.day], from: last, to: Date()).day == 1 {
                        streak += 1
                    } else { streak = 1 }
                    UserDefaults.standard.set(streak, forKey: "xclusive_buddy_streak")
                    UserDefaults.standard.set(today, forKey: "xclusive_buddy_last")
                    todayDone = true
                    message = L("Checked in! +5 XP")
                    LearnProgressStore.shared.addXP(5, activity: "Language buddy check-in")
                }.buttonStyle(.borderedProminent)
            }
            if !message.isEmpty { Text(message).font(.subheadline).foregroundStyle(.green) }
            Text(L("On-device — your buddy streak lives on this phone.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
        .navigationTitle(L("Language Buddy"))
    }
}
