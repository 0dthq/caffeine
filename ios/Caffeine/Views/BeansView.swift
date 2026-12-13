import SwiftUI
import SwiftData

struct BeansView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BeanBag.createdAt, order: .reverse) private var allBeans: [BeanBag]
    @State private var showArchived = false
    @State private var editing: BeanBag?
    @State private var adding = false

    private var beans: [BeanBag] { allBeans.filter { showArchived || !$0.isArchived } }

    var body: some View {
        NavigationStack {
            List {
                if let active = BeanListOrder.active(in: beans) {
                    Section { row(active) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowSeparator(.hidden)
                }
                let others = BeanListOrder.others(in: beans)
                if !others.isEmpty {
                    Section(BeanListOrder.active(in: beans) == nil ? "" : "Other bags") {
                        ForEach(others) { bean in row(bean) }
                            .onDelete { idx in
                                for i in idx { context.delete(others[i]) }
                                try? context.save()
                            }
                            .listRowBackground(Theme.card.opacity(0.5))
                    }
                }
            }.themeList()
            .overlay {
                if beans.isEmpty {
                    ContentUnavailableView("No beans yet", systemImage: "leaf",
                                           description: Text("Add the bag you're brewing and it goes on every new shot."))
                }
            }
            .navigationTitle("Beans")
            .settingsGear()
            .toolbar {
                Menu("Options", systemImage: "ellipsis.circle") {
                    Toggle("Show archived", isOn: $showArchived)
                }
                Button("Add", systemImage: "plus") { adding = true }
            }
            .sheet(isPresented: $adding) {
                BeanEditView(bean: nil) { new in
                    context.insert(new)
                    makeActive(new)
                }
            }
            .sheet(item: $editing) { bean in
                BeanEditView(bean: bean) { _ in try? context.save() }
            }
        }
    }

    @ViewBuilder
    private func row(_ bean: BeanBag) -> some View {
        Button { editing = bean } label: {
            if bean.isActive { ActiveBagCard(bean: bean) } else { BeanRow(bean: bean) }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            if bean.isActive {
                Button("Stop using") { bean.isActive = false; try? context.save() }.tint(Theme.estimateFill)
            } else {
                Button("Use") { makeActive(bean) }.tint(Theme.accentFill)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(bean.isArchived ? "Unarchive" : "Archive") {
                bean.isArchived.toggle()
                if bean.isArchived { bean.isActive = false }
                try? context.save()
            }.tint(Theme.borderStrong)
        }
    }

    private func makeActive(_ bean: BeanBag) {
        for b in allBeans { b.isActive = false }
        bean.isActive = true
        try? context.save()
    }
}

/// Which bag is pinned and which go below it.
enum BeanListOrder {
    static func active(in beans: [BeanBag]) -> BeanBag? { beans.first { $0.isActive && !$0.isArchived } }
    static func others(in beans: [BeanBag]) -> [BeanBag] { beans.filter { $0 !== active(in: beans) } }
}

/// The bag in use: a highlighted card with an ACTIVE pill, its origin line, roasted-ago, grind and RPM.
struct ActiveBagCard: View {
    let bean: BeanBag

    private var originLine: String { [bean.origin, bean.process, bean.roastLevel].filter { !$0.isEmpty }.joined(separator: " · ") }
    private var grindLine: String {
        var parts: [String] = []
        if !bean.defaultGrind.isEmpty { parts.append("Grind \(bean.defaultGrind)") }
        if let r = bean.defaultGrindRPM { parts.append("\(Int(r)) RPM") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2 * Theme.unit) {
            HStack(alignment: .firstTextBaseline) {
                Text(bean.roaster.isEmpty ? bean.name : bean.roaster).themeText(.title, color: Theme.textPrimary)
                Spacer(minLength: 8)
                ThemePill(text: "ACTIVE", tone: .live)
            }
            if !bean.roaster.isEmpty { Text(bean.name).themeText(.value, color: Theme.textBody) }
            if !originLine.isEmpty { Text(originLine).themeText(.subline) }
            if let d = bean.daysOffRoast { Text("Roasted \(d) days ago").themeText(.subline) }
            if !grindLine.isEmpty { Text(grindLine).themeText(.subline, color: Theme.accent) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous).strokeBorder(Theme.accentFill.opacity(0.6), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("active-bag-card")
    }
}

/// One of the other bags.
struct BeanRow: View {
    let bean: BeanBag

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(bean.name).themeText(.value, color: bean.isArchived ? Theme.textSecondary : Theme.textPrimary)
            Text([bean.roaster, bean.origin].filter { !$0.isEmpty }.joined(separator: " · ")).themeText(.caption)
            if let d = bean.daysOffRoast { Text("\(d) days off roast").themeText(.caption) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct BeanEditView: View {
    let bean: BeanBag?
    let onSave: (BeanBag) -> Void

    init(bean: BeanBag?, onSave: @escaping (BeanBag) -> Void) {
        self.bean = bean
        self.onSave = onSave
    }
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var roaster = ""
    @State private var origin = ""
    @State private var process = ""
    @State private var roastLevel = ""
    @State private var hasRoastDate = false
    @State private var roastDate = Date()
    @State private var notes = ""
    @State private var defaultGrind = ""
    @State private var defaultRPM: Double?
    @State private var scanning = false
    @Environment(CoachModel.self) private var coach

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Roaster", text: $roaster)
                TextField("Origin", text: $origin)
                TextField("Process", text: $process)
                TextField("Roast level", text: $roastLevel)
                Toggle("Roast date", isOn: $hasRoastDate)
                if hasRoastDate {
                    DatePicker("Roasted on", selection: $roastDate, in: ...Date(), displayedComponents: .date)
                }
                TextField("Tasting notes", text: $notes, axis: .vertical)
                Section {
                    TextField("Grind setting", text: $defaultGrind)
                    HStack {
                        Text("Grinder speed")
                        Spacer()
                        TextField("RPM", value: $defaultRPM, format: .number.precision(.fractionLength(0...0)))
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 80)
                    }
                } header: {
                    Text("Usual grind for this bag")
                } footer: {
                    Text("New shots start with these when this bag is in use.")
                }.listRowBackground(Theme.card.opacity(0.5))
            }.themeList()
            .navigationTitle(bean == nil ? "New beans" : "Edit beans")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Scan a bag", systemImage: "text.viewfinder") { scanning = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $scanning) {
                BeanScanView { read in
                    if !read.name.isEmpty { name = read.name }
                    if !read.roaster.isEmpty { roaster = read.roaster }
                    if !read.origin.isEmpty { origin = read.origin }
                    if !read.process.isEmpty { process = read.process }
                    if !read.roastLevel.isEmpty { roastLevel = read.roastLevel }
                    if !read.notes.isEmpty { notes = read.notes }
                    if let d = BeanScanView.date(read.roastDate) { hasRoastDate = true; roastDate = d }
                }
            }
        }
    }

    private func load() {
        guard let b = bean else { return }
        name = b.name; roaster = b.roaster; origin = b.origin; process = b.process; roastLevel = b.roastLevel; notes = b.notes
        defaultGrind = b.defaultGrind; defaultRPM = b.defaultGrindRPM
        if let d = b.roastDate { hasRoastDate = true; roastDate = d }
    }

    private func save() {
        let b = bean ?? BeanBag(name: name)
        b.name = name; b.roaster = roaster; b.origin = origin; b.process = process; b.roastLevel = roastLevel; b.notes = notes
        b.defaultGrind = defaultGrind; b.defaultGrindRPM = defaultRPM
        b.roastDate = hasRoastDate ? roastDate : nil
        onSave(b)
        dismiss()
    }
}
