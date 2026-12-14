import SwiftUI
import SwiftData
import CaffeineKit

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query(sort: \ShotRecord.startedAt, order: .reverse) private var shots: [ShotRecord]

    /// The shots grouped into dated sections (Today / Yesterday / Earlier this week / Earlier this month / <Month Year>).
    /// `shots` already arrives newest-first, so each run of the same section stays contiguous.
    private var sections: [(title: String, shots: [ShotRecord])] {
        let now = Date(); let cal = Calendar.current
        var out: [(String, [ShotRecord])] = []
        for shot in shots {
            let title = Self.sectionTitle(shotSection(for: shot.startedAt, now: now, calendar: cal))
            if out.last?.0 == title { out[out.count - 1].1.append(shot) } else { out.append((title, [shot])) }
        }
        return out.map { (title: $0.0, shots: $0.1) }
    }

    private static func sectionTitle(_ s: ShotSection) -> String {
        switch s {
        case .today: return "Today"
        case .yesterday: return "Yesterday"
        case .thisWeek: return "Earlier this week"
        case .thisMonth: return "Earlier this month"
        case .older(let y, let m):
            let d = Calendar.current.date(from: DateComponents(year: y, month: m, day: 1)) ?? .now
            return d.formatted(.dateTime.month(.wide).year())
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if shots.isEmpty {
                    ContentUnavailableView("No shots yet", systemImage: "chart.xyaxis.line",
                                           description: Text("Pull a shot on your Meticulous, or with a connected scale, and it shows up here."))
                        .themePage()
                } else {
                    List {
                        ForEach(sections, id: \.title) { section in
                            Section(section.title) {
                                ForEach(section.shots) { shot in
                                    NavigationLink(value: shot) { ShotRow(shot: shot) }
                                }
                                .onDelete { idx in
                                    for i in idx { context.delete(section.shots[i]) }
                                    try? context.save()
                                }.listRowBackground(Theme.card.opacity(0.5))
                            }
                        }
                    }.themeList()
                }
            }
            .navigationTitle("Shots")
            .settingsGear()
            .refreshable {
                if let client = settings.machineClient { await ShotSaver(context: context, settings: settings).syncHistory(from: client) }
            }
            .navigationDestination(for: ShotRecord.self) { ShotDetailView(shot: $0) }
        }
    }
}

struct ShotRow: View {
    let shot: ShotRecord

    /// "Dec 13, 4:05 PM": short enough for one line at the row's width.
    static let dateStyle = Date.FormatStyle().month(.abbreviated).day().hour().minute()

    static func numbers(_ m: ShotMetrics) -> String {
        var parts = [String(format: "%.0f s", m.duration), String(format: "%.1f g", m.finalWeight)]
        if let p = m.peakPressure { parts.append(String(format: "%.1f bar", p)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let m = shot.metrics
        // Compact row: the text block on the left, a small trailing sparkline — about half the height of a full-width chart per row,
        // so a dated section shows several shots at a glance.
        HStack(spacing: 3 * Theme.unit) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Theme.unit) {
                    Text(shot.name).font(Theme.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if let r = shot.rating { Text(String(repeating: "★", count: r)).font(Theme.sans(11, .medium, relativeTo: .caption2)).foregroundStyle(Theme.accent) }
                }
                Text("\(shot.startedAt.formatted(Self.dateStyle)) · \(shot.source.displayName)")
                    .font(Theme.mono(11, .medium, relativeTo: .caption2)).foregroundStyle(Theme.textTertiary).lineLimit(1)
                Text(Self.numbers(m))
                    .font(Theme.mono(12, .medium, relativeTo: .caption)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: Theme.unit)
            Sparkline(samples: shot.samples).frame(width: 92, height: 44)
        }
        .padding(.vertical, 2)
    }
}

struct ShotDetailView: View {
    @Bindable var shot: ShotRecord

    init(shot: ShotRecord) {
        _shot = Bindable(wrappedValue: shot)
    }
    @Environment(CoachModel.self) private var coach
    @Environment(ProStore.self) private var store
    @Query(sort: \BeanBag.createdAt, order: .reverse) private var beans: [BeanBag]
    @Query(sort: \ShotRecord.startedAt, order: .reverse) private var allShots: [ShotRecord]

    private var siblings: [ShotRecord] {
        allShots.filter { $0.id != shot.id && $0.source.isScale == shot.source.isScale
            && (shot.source.isScale || $0.profileName == shot.profileName) && $0.startedAt < shot.startedAt }
            .prefix(5).map { $0 }
    }

    var body: some View {
        @Bindable var coach = coach
        Form {
            Section {
                ShotChart(samples: shot.samples, zoomable: true, height: 340,
                          stages: stageBands(profileJSON: shot.profileJSON, samples: shot.samples),
                          ghost: ghostShot(for: shot.profileName, in: allShots, excluding: shot)?.samples ?? [])
                MetricsRow(metrics: shot.metrics, dose: shot.doseGrams)
                LabeledContent("Peak flow", value: String(format: "%.1f g/s", shot.metrics.peakFlow))
                if let d = shot.metrics.firstDrip { LabeledContent("First drip", value: String(format: "%.0f s", d)) }
                LabeledContent("Readings", value: "\(shot.samples.count)")
                if !shot.profileName.isEmpty { LabeledContent("Profile", value: shot.profileName) }
            }.listRowBackground(Theme.card.opacity(0.5))
            Section("Your notes") {
                TextField("Name", text: $shot.name)
                Picker("Rating", selection: $shot.rating) {
                    Text("None").tag(Int?.none)
                    ForEach(1...5, id: \.self) { Text(String(repeating: "★", count: $0)).tag(Int?.some($0)) }
                }
                Picker("Taste", selection: $shot.tasteRaw) {
                    Text("Not set").tag(String?.none)
                    ForEach(Taste.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(String?.some($0.rawValue)) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Dose")
                    Spacer()
                    TextField("g", value: $shot.doseGrams, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text("g")
                }
                TextField("Grind setting", text: $shot.grind)
                HStack {
                    Text("Grinder speed")
                    Spacer()
                    TextField("RPM", value: $shot.grindRPM, format: .number.precision(.fractionLength(0...0)))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text("rpm")
                }
                Picker("Beans", selection: $shot.bean) {
                    Text("None").tag(BeanBag?.none)
                    ForEach(beans) { Text($0.name).tag(BeanBag?.some($0)) }
                }
                TextField("Note", text: $shot.note, axis: .vertical)
                HStack {
                    Button(voice.listening ? "Stop" : "Dictate a note", systemImage: voice.listening ? "stop.circle.fill" : "mic") {
                        if voice.listening {
                            voice.stop()
                        } else {
                            Task { await voice.start() }
                        }
                    }
                    if voice.listening { Text(voice.text).font(.footnote).foregroundStyle(Theme.textSecondary).lineLimit(2) }
                }
                EmptyView().onChange(of: voice.listening) { was, now in
                    guard was, !now, !voice.text.isEmpty else { return }
                    shot.note += (shot.note.isEmpty ? "" : " ") + voice.text
                    voice.clearText()
                }
                if let m = voice.message { Text(m).font(.footnote).foregroundStyle(Theme.textSecondary) }
            }.listRowBackground(Theme.card.opacity(0.5))
            coachSection
            compareSection
        }.themeList()
        .navigationTitle(shot.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Coach", isPresented: Binding(get: { coach.message != nil }, set: { if !$0 { coach.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(coach.message ?? "")
        }
    }

    @State private var comparing: ShotRecord?
    @State private var voice = VoiceNote()

    /// Other shots to compare this one with: same kind of shot and, for machine shots, the same profile.
    private var comparable: [ShotRecord] {
        allShots.filter { $0.id != shot.id && $0.source.isScale == shot.source.isScale && (shot.source.isScale || $0.profileName == shot.profileName) }
            .prefix(20).map { $0 }
    }

    @ViewBuilder private var compareSection: some View {
        if !comparable.isEmpty {
            Section {
                Menu("Compare with another shot", systemImage: "arrow.left.arrow.right") {
                    ForEach(comparable) { other in
                        Button("\(other.name) · \(other.startedAt.formatted(.dateTime.month().day().hour().minute()))") { comparing = other }
                    }
                }
            } footer: {
                Text("The coach compares the two shots side by side.\(ProStore.proLabel)")
            }.listRowBackground(Theme.card.opacity(0.5))
            .sheet(item: $comparing) { CompareView(a: shot, b: $0) }
        }
    }

    @ViewBuilder private var coachSection: some View {
        Section {
            if let summary = shot.analysisSummary {
                if let score = shot.analysisScore {
                    LabeledContent("Coach's score", value: "\(score)/10" + (shot.analysisLabel.map { " · \($0)" } ?? ""))
                }
                ShotAnalysisView(shot: shot, summary: summary)
            }
            if let change = shot.suggestionChange {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next shot: \(change)").font(.headline)
                    if let why = shot.suggestionRationale { Text(why).foregroundStyle(Theme.textSecondary) }
                    if let c = shot.suggestionConfidence, !c.isEmpty { Text("Confidence: \(c)").font(.caption).foregroundStyle(Theme.textSecondary) }
                    if let k = shot.suggestionVarKey, let after = shot.suggestionAfter {
                        if let before = shot.suggestionBefore {
                            Text("\(k): \(before.formatted()) → \(after.formatted())").font(.callout.monospacedDigit())
                        }
                        ApplyChangeButton(change: .setVariable(key: k, value: after), profileName: shot.profileName, profileJSON: shot.profileJSON)
                    }
                }
            }
            if coach.working.contains(shot.id) {
                HStack { ProgressView(); Text("Asking the coach…") }
            } else if coach.isAvailable {
                Button(shot.analysisSummary == nil ? "Analyze this shot" : "Analyze again", systemImage: "sparkles") {
                    Task { await coach.analyze(shot) }
                }
                Button("What should I change next?", systemImage: "arrow.triangle.2.circlepath") {
                    Task { await coach.coach(shot, siblings: siblings) }
                }
            }
        } header: {
            Text("AI coach")
        } footer: {
            if !ProStore.everythingFree, let q = coach.quota, !q.pro {
                Text("\(q.freeLeft) of \(q.freePerMonth) free analyses left this month. Caffeine Pro includes unlimited analysis and the coach.")
            } else if !coach.isAvailable {
                Text("The coach isn't set up in this build.")
            } else {
                Text("Asking the coach sends this shot's readings and notes to Caffeine's coach service and its AI provider. The service doesn't store them.")
            }
        }.listRowBackground(Theme.card.opacity(0.5))
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
