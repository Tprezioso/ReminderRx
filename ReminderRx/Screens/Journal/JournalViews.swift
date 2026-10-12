//
//  JournalViews.swift
//  ReminderRx
//

import Charts
import ReminderRxKit
import SwiftData
import SwiftUI

// MARK: - Today card

/// "How are you feeling?" on Today. One entry per person per day; tapping edits it.
struct TodayJournalCard: View {
    let now: Date
    @Binding var paywall: PlusFeature?

    @Environment(AppRouter.self) private var router
    @Environment(PurchaseManager.self) private var purchases
    @Query(sort: \SymptomEntry.day, order: .reverse) private var entries: [SymptomEntry]
    @Query private var people: [Person]
    @State private var isEditing = false

    private var person: Person? {
        guard let id = router.personFilter.journalPersonID else { return nil }
        return people.first { $0.id == id }
    }

    private var todayEntry: SymptomEntry? {
        let today = Calendar.current.startOfDay(for: now)
        return entries.first { $0.day == today && router.personFilter.includes($0) }
    }

    var body: some View {
        Section {
            Button {
                purchases.unlock(.journal, paywall: $paywall) { isEditing = true }
            } label: {
                HStack(spacing: 12) {
                    if let entry = todayEntry {
                        Text(entry.moodEmoji).font(.largeTitle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Feeling \(SymptomEntry.moodTitle(entry.mood).lowercased()) today")
                                .font(.headline)
                            Text(entry.tags.isEmpty ? "No symptoms" : entry.tags.joined(separator: ", "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else {
                        Image(systemName: "book.closed.fill")
                            .font(.title2)
                            .foregroundStyle(.purple)
                            .frame(width: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.map { "How is \($0.name) feeling?" } ?? "How are you feeling?")
                                .font(.headline)
                            Text("Log your mood and any side effects")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if !purchases.isPlus {
                        Image(systemName: "sparkles").foregroundStyle(.tint)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $isEditing) {
            JournalEntrySheet(day: now, person: person, existing: todayEntry)
        }
    }
}

// MARK: - Entry sheet

struct JournalEntrySheet: View {
    let day: Date
    let person: Person?
    let existing: SymptomEntry?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 3
    @State private var severity = 1
    @State private var tags: [String] = []
    @State private var note = ""
    @State private var customTag = ""

    private var allTags: [String] {
        SymptomEntry.commonTags + tags.filter { !SymptomEntry.commonTags.contains($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mood") {
                    HStack {
                        ForEach(1...5, id: \.self) { value in
                            Button {
                                mood = value
                            } label: {
                                VStack(spacing: 4) {
                                    Text(SymptomEntry.moodEmoji(value))
                                        .font(.system(size: 34))
                                        .scaleEffect(mood == value ? 1.15 : 0.9)
                                        .opacity(mood == value ? 1 : 0.5)
                                    Text(SymptomEntry.moodTitle(value))
                                        .font(.caption2)
                                        .foregroundStyle(mood == value ? .primary : .secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(mood == value ? .isSelected : [])
                        }
                    }
                    .animation(.snappy, value: mood)
                    .sensoryFeedback(.selection, trigger: mood)
                }

                Section("Symptoms & side effects") {
                    FlowLayout(spacing: 8) {
                        ForEach(allTags, id: \.self) { tag in
                            let isOn = tags.contains(tag)
                            Button(tag) {
                                if isOn { tags.removeAll { $0 == tag } } else { tags.append(tag) }
                            }
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(isOn ? .white : .primary)
                            .background(isOn ? AnyShapeStyle(Color.purple) : AnyShapeStyle(.fill.tertiary), in: .capsule)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        TextField("Add your own", text: $customTag)
                            .onSubmit(addCustomTag)
                        Button("Add", action: addCustomTag)
                            .disabled(customTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !tags.isEmpty {
                        Picker("How bad", selection: $severity) {
                            ForEach(1...3, id: \.self) { Text(SymptomEntry.severityTitles[$0]).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section("Note") {
                    TextField("Anything else worth remembering", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }

                if existing != nil {
                    Section {
                        Button("Delete Entry", role: .destructive) {
                            if let existing { modelContext.delete(existing) }
                            try? modelContext.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(person.map { "\($0.name) · \(day.formatted(.dateTime.month().day()))" } ?? day.formatted(.dateTime.weekday(.wide).month().day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm, action: save)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func addCustomTag() {
        let tag = customTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }
        if !tags.contains(tag) { tags.append(tag) }
        customTag = ""
    }

    private func load() {
        guard let existing else { return }
        mood = existing.mood
        severity = max(existing.severity, 1)
        tags = existing.tags
        note = existing.note
    }

    private func save() {
        let entry = existing ?? SymptomEntry(day: day, mood: mood)
        if existing == nil {
            modelContext.insert(entry)
            entry.person = person
        }
        entry.mood = mood
        entry.tags = tags
        entry.severity = tags.isEmpty ? 0 : severity
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.loggedAt = .now
        try? modelContext.save()
        dismiss()
    }
}

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

// MARK: - History

/// Mood over the selected range and the journal entries in it.
struct JournalHistorySection: View {
    let entries: [SymptomEntry]
    let start: Date
    let end: Date

    @State private var editing: SymptomEntry?

    var body: some View {
        if !entries.isEmpty {
            Section {
                MoodChart(entries: entries, start: start, end: end)
                    .frame(height: 140)
                    .padding(.vertical, 8)
            } header: {
                Text("Mood")
            }
            Section("Journal") {
                ForEach(entries.prefix(30)) { entry in
                    Button {
                        editing = entry
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Text(entry.moodEmoji).font(.title)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.day.formatted(.dateTime.weekday(.wide).month().day())).font(.headline)
                                if !entry.tags.isEmpty {
                                    Text("\(entry.tags.joined(separator: ", ")) · \(entry.severityTitle)")
                                        .font(.subheadline)
                                }
                                if !entry.note.isEmpty {
                                    Text(entry.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .sheet(item: $editing) { entry in
                JournalEntrySheet(day: entry.day, person: entry.person, existing: entry)
            }
        }
    }
}

struct MoodChart: View {
    let entries: [SymptomEntry]
    let start: Date
    let end: Date

    var body: some View {
        Chart(entries) { entry in
            LineMark(x: .value("Day", entry.day, unit: .day), y: .value("Mood", entry.mood))
                .interpolationMethod(.monotone)
                .foregroundStyle(.purple)
            PointMark(x: .value("Day", entry.day, unit: .day), y: .value("Mood", entry.mood))
                .foregroundStyle(entry.tags.isEmpty ? Color.purple : Color.orange)
                .symbolSize(entry.tags.isEmpty ? 30 : 60)
        }
        .chartYScale(domain: 1...5)
        .chartXScale(domain: Calendar.current.startOfDay(for: start)...end)
        .chartYAxis {
            AxisMarks(values: [1, 3, 5]) { value in
                AxisGridLine()
                AxisValueLabel { Text(SymptomEntry.moodEmoji(value.as(Int.self) ?? 3)) }
            }
        }
    }
}

// MARK: - PDF

/// Report pages for the journal: a mood chart and the entries, newest first.
@MainActor
enum JournalReportPages {
    static func pages(entries: [SymptomEntry], start: Date, end: Date) -> [AnyView] {
        guard !entries.isEmpty else { return [] }
        let sorted = entries.sorted { $0.day > $1.day }
        let first = Array(sorted.prefix(16))
        var pages = [AnyView(
            VStack(alignment: .leading, spacing: 18) {
                ReportSection("Mood") {
                    MoodChart(entries: entries, start: start, end: end).frame(height: 130)
                }
                ReportSection("Symptom Journal") { JournalTable(entries: first) }
            }
        )]
        var rest = sorted.dropFirst(16)
        while !rest.isEmpty {
            let chunk = Array(rest.prefix(26))
            rest = rest.dropFirst(26)
            pages.append(AnyView(ReportSection("Symptom Journal (continued)") { JournalTable(entries: chunk) }))
        }
        return pages
    }
}

private struct JournalTable: View {
    let entries: [SymptomEntry]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                ForEach(["Date", "Mood", "Symptoms", "Note"], id: \.self) {
                    Text($0).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                }
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(entries) { entry in
                GridRow(alignment: .top) {
                    Text(entry.day.formatted(.dateTime.month(.abbreviated).day())).font(.system(size: 9))
                    Text("\(entry.moodEmoji) \(SymptomEntry.moodTitle(entry.mood))").font(.system(size: 9))
                    Text(entry.tags.isEmpty ? "—" : "\(entry.tags.joined(separator: ", ")) (\(entry.severityTitle.lowercased()))")
                        .font(.system(size: 9))
                        .frame(maxWidth: 190, alignment: .leading)
                    Text(entry.note).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(3)
                }
            }
        }
    }
}
