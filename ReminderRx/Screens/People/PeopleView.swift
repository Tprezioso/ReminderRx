//
//  PeopleView.swift
//  ReminderRx
//

import ReminderRxKit
import SwiftData
import SwiftUI

/// Settings › People: the device owner ("Me") plus anyone else whose medications are tracked.
struct PeopleView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(PurchaseManager.self) private var purchases
    @Environment(AppRouter.self) private var router
    @Query(sort: \Person.createdAt) private var people: [Person]
    @State private var editing: PersonEditorRoute?
    @State private var pendingDelete: Person?
    @State private var paywall: PlusFeature?

    var body: some View {
        List {
            Section {
                Label("Me", systemImage: "person.crop.circle.fill")
                ForEach(people) { person in
                    Button {
                        editing = .edit(person)
                    } label: {
                        HStack {
                            Label {
                                Text(person.name).foregroundStyle(.primary)
                            } icon: {
                                Image(systemName: person.symbolName).foregroundStyle(person.color.color)
                            }
                            Spacer()
                            Text("\(person.medications?.count ?? 0) medications")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = person }
                    }
                }
                Button("Add Person", systemImage: "plus.circle.fill") {
                    purchases.unlock(.people, paywall: $paywall) { editing = .new }
                }
            } footer: {
                Text("Track medications for a parent, a child, or a pet. Their reminders show their name, and Today, Medications and History can show one person at a time.")
            }
        }
        .navigationTitle("People")
        .sheet(item: $editing) { route in
            PersonEditorView(route: route)
        }
        .plusPaywall($paywall)
        .confirmationDialog(
            "Delete \(pendingDelete?.name ?? "")?",
            isPresented: Binding { pendingDelete != nil } set: { if !$0 { pendingDelete = nil } },
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { person in
            let count = person.medications?.count ?? 0
            if count > 0 {
                Button("Move \(count) Medication\(count == 1 ? "" : "s") to Me") { delete(person, keepingMedications: true) }
                Button("Delete \(person.name) and \(count) Medication\(count == 1 ? "" : "s")", role: .destructive) {
                    delete(person, keepingMedications: false)
                }
            } else {
                Button("Delete \(person.name)", role: .destructive) { delete(person, keepingMedications: true) }
            }
        } message: { person in
            Text("Journal entries for \(person.name) are deleted too.")
        }
    }

    private func delete(_ person: Person, keepingMedications: Bool) {
        if !keepingMedications {
            for medication in person.medications ?? [] { modelContext.delete(medication) }
        }
        for entry in person.symptomEntries ?? [] { modelContext.delete(entry) }
        if router.personFilter == .person(person.id) { router.personFilter = .everyone }
        modelContext.delete(person)
        DoseActions(context: modelContext).commit()
    }
}

enum PersonEditorRoute: Identifiable {
    case new
    case edit(Person)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let person): person.id.uuidString
        }
    }
}

struct PersonEditorView: View {
    static let symbols = ["person.fill", "figure.and.child.holdinghands", "figure.child", "figure.2", "heart.fill", "pawprint.fill", "cat.fill", "dog.fill"]

    let route: PersonEditorRoute
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color: MedColor = .teal
    @State private var symbolName = "person.fill"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Image(systemName: symbolName)
                            .font(.system(size: 40))
                            .foregroundStyle(.white)
                            .frame(width: 84, height: 84)
                            .background(color.gradient, in: .circle)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                    TextField("Name, e.g. Mom", text: $name)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                Section("Color") {
                    HStack {
                        ForEach(MedColor.allCases) { option in
                            Button {
                                color = option
                            } label: {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if option == color {
                                            Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.rawValue.capitalized)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { symbol in
                            Button {
                                symbolName = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .frame(width: 48, height: 48)
                                    .foregroundStyle(symbol == symbolName ? .white : .primary)
                                    .background(symbol == symbolName ? AnyShapeStyle(color.color) : AnyShapeStyle(.fill.tertiary), in: .rect(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "New Person" : "Edit Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var isNew: Bool { if case .new = route { true } else { false } }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func load() {
        guard case .edit(let person) = route else { return }
        name = person.name
        color = person.color
        symbolName = person.symbolName
    }

    private func save() {
        let person: Person
        switch route {
        case .new:
            person = Person(name: trimmedName)
            modelContext.insert(person)
        case .edit(let existing):
            person = existing
        }
        person.name = trimmedName
        person.color = color
        person.symbolName = symbolName
        // Reminder titles include the person's name.
        DoseActions(context: modelContext).commit()
        dismiss()
    }
}

/// Toolbar menu to show everyone, just me, or one person. Hidden until someone is added.
struct PersonFilterMenu: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \Person.createdAt) private var people: [Person]

    var body: some View {
        @Bindable var router = router
        if !people.isEmpty {
            Menu {
                Picker("Person", selection: $router.personFilter) {
                    Label("Everyone", systemImage: "person.2.fill").tag(PersonFilter.everyone)
                    Label("Me", systemImage: "person.crop.circle.fill").tag(PersonFilter.me)
                    ForEach(people) { person in
                        Label(person.name, systemImage: person.symbolName).tag(PersonFilter.person(person.id))
                    }
                }
            } label: {
                Label("Person", systemImage: router.personFilter == .everyone ? "person.2.circle" : "person.2.circle.fill")
            }
        }
    }
}

/// A small label naming whose medication this is. Hidden for the device owner, and while the
/// list is already filtered to one person.
struct PersonTag: View {
    let person: Person?
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let person, router.personFilter == .everyone {
            Label(person.name, systemImage: person.symbolName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(person.color.color)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(person.color.color.opacity(0.15), in: .capsule)
                .labelStyle(.titleAndIcon)
        }
    }
}

enum PersonFilter: Hashable {
    case everyone, me
    case person(UUID)

    func includes(_ medication: Medication) -> Bool {
        switch self {
        case .everyone: true
        case .me: medication.person == nil
        case .person(let id): medication.person?.id == id
        }
    }

    /// Whose journal to show: one person's, or the device owner's (`nil`) for Everyone and Me,
    /// since a journal mixing people wouldn't make sense.
    var journalPersonID: UUID? {
        if case .person(let id) = self { id } else { nil }
    }

    func includes(_ entry: SymptomEntry) -> Bool {
        entry.person?.id == journalPersonID
    }

    /// The report title for this filter.
    func title(people: [Person]) -> String {
        switch self {
        case .everyone: "Everyone"
        case .me: "Me"
        case .person(let id): people.first { $0.id == id }?.name ?? "Me"
        }
    }
}
