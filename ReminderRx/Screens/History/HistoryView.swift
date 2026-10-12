//
//  HistoryView.swift
//  ReminderRx
//

import Charts
import ReminderRxKit
import SwiftData
import SwiftUI

struct HistoryView: View {
    enum Range: Int, CaseIterable, Identifiable {
        case week = 7
        case month = 30
        case quarter = 90
        case year = 365

        var id: Self { self }
        var title: String {
            switch self {
            case .week: "7 Days"
            case .month: "30 Days"
            case .quarter: "90 Days"
            case .year: "1 Year"
            }
        }
        /// 90 days and 1 year are Plus; 7 and 30 days stay free.
        var requiresPlus: Bool { rawValue > 30 }
        /// Long ranges chart weekly so bars stay readable.
        var isWeekly: Bool { rawValue > 35 }
    }

    @Environment(AppRouter.self) private var router
    @Environment(PurchaseManager.self) private var purchases
    @Query(sort: \Medication.name) private var allMedications: [Medication]
    @Query(sort: \Person.createdAt) private var people: [Person]
    @Query(sort: \SymptomEntry.day, order: .reverse) private var journal: [SymptomEntry]

    private var medications: [Medication] { allMedications.filter { router.personFilter.includes($0) } }
    @Query(sort: \DoseLog.loggedAt, order: .reverse) private var logs: [DoseLog]
    @State private var range: Range = .week
    @State private var medicationFilter: UUID?
    @State private var paywall: PlusFeature?
    @State private var isExporting = false
    @State private var isShowingEffects = false

    private var calculator: AdherenceCalculator { AdherenceCalculator() }

    private var filteredMedications: [Medication] {
        guard let medicationFilter else { return medications }
        return medications.filter { $0.id == medicationFilter }
    }

    var body: some View {
        NavigationStack {
            Group {
                if medications.isEmpty {
                    ContentUnavailableView(
                        "No history yet",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Once you start logging doses, your streaks and adherence show up here.")
                    )
                } else {
                    content(now: .now)
                }
            }
            .background(BrandBackground())
            .navigationTitle("History")
            .plusPaywall($paywall)
            .navigationDestination(isPresented: $isShowingEffects) { EffectsView() }
            #if DEBUG
            .onChange(of: router.debugExport, initial: true) { if router.debugExport { isExporting = true } }
            .task {
                let days = UserDefaults.standard.integer(forKey: "debugRange")
                if let debugRange = Range(rawValue: days) { range = debugRange }
                if ProcessInfo.processInfo.arguments.contains("-debugEffects") { isShowingEffects = true }
            }
            #endif
            .sheet(isPresented: $isExporting) {
                ReportExportView(
                    medications: filteredMedications,
                    journal: journal.filter { router.personFilter.includes($0) },
                    title: reportTitle
                )
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { router.isShowingSettings = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    PersonFilterMenu()
                }
                ToolbarItem(placement: .primaryAction) {
                    filterMenu
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Export", systemImage: "square.and.arrow.up") {
                        purchases.unlock(.reports, paywall: $paywall) { isExporting = true }
                    }
                    .disabled(medications.isEmpty)
                }
            }
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Medication", selection: $medicationFilter) {
                Text("All Medications").tag(UUID?.none)
                ForEach(medications) { medication in
                    Text(medication.name).tag(UUID?.some(medication.id))
                }
            }
        } label: {
            Label("Filter", systemImage: medicationFilter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
    }

    private var reportTitle: String {
        let who = people.isEmpty ? nil : router.personFilter.title(people: people)
        let what = medicationFilter == nil ? nil : filteredMedications.first?.name
        let title = [who, what].compactMap(\.self).joined(separator: " · ")
        return title.isEmpty ? "All medications" : title
    }

    /// Choosing a Plus range without Plus shows the paywall instead.
    private var rangeSelection: Binding<Range> {
        Binding {
            range
        } set: { newValue in
            if newValue.requiresPlus && !purchases.isPlus {
                paywall = .insights
            } else {
                withAnimation { range = newValue }
            }
        }
    }

    private func content(now: Date) -> some View {
        let snapshots = filteredMedications.map(\.snapshot)
        let ids = Set(filteredMedications.map(\.id))
        let logSnapshots = logs.compactMap(\.snapshot).filter { ids.contains($0.medicationID) }
        let days = calculator.lastDays(range.rawValue, medications: snapshots, logs: logSnapshots, now: now)
        let rate = calculator.rate(lastDays: range.rawValue, medications: snapshots, logs: logSnapshots, now: now)

        return List {
            Section {
                Picker("Range", selection: rangeSelection) {
                    ForEach(Range.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                HStack(spacing: 12) {
                    StatTile(
                        value: "\(calculator.currentStreak(medications: snapshots, logs: logSnapshots, now: now))",
                        unit: "days",
                        title: "Current streak",
                        symbolName: "flame.fill",
                        tint: .orange
                    )
                    StatTile(
                        value: "\(calculator.bestStreak(medications: snapshots, logs: logSnapshots, now: now))",
                        unit: "days",
                        title: "Best streak",
                        symbolName: "trophy.fill",
                        tint: .yellow
                    )
                    StatTile(
                        value: rate.map { "\(Int(($0 * 100).rounded()))" } ?? "–",
                        unit: rate == nil ? "" : "%",
                        title: "Doses taken",
                        symbolName: "checkmark.seal.fill",
                        tint: .accentColor
                    )
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                AdherenceChart(days: range.isWeekly ? calculator.weekly(days) : days, range: range)
            } header: {
                Text(range.isWeekly ? "Weekly adherence" : "Daily adherence")
            } footer: {
                Text("Share of scheduled doses taken each \(range.isWeekly ? "week" : "day"). Tap a bar for details.")
            }

            Section {
                Button {
                    purchases.unlock(.effects, paywall: $paywall) { isShowingEffects = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(LinearGradient(colors: Theme.brandColors, startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Medication Effects").font(.headline)
                            Text("Blood pressure, glucose, heart rate, weight and sleep from Health, next to your medications")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: purchases.isPlus ? "chevron.right" : "sparkles")
                            .foregroundStyle(purchases.isPlus ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }

            InsightsSection(medications: filteredMedications, days: range.rawValue, now: now, paywall: $paywall)

            if purchases.isPlus {
                let start = Calendar.current.date(byAdding: .day, value: -(range.rawValue - 1), to: Calendar.current.startOfDay(for: now)) ?? now
                JournalHistorySection(
                    entries: journal.filter { router.personFilter.includes($0) && $0.day >= start },
                    start: start,
                    end: now
                )
            }

            DoseLogSections(
                medications: filteredMedications,
                logs: logs.filter { $0.medication.map { ids.contains($0.id) } ?? false },
                // The full log of a year would be overwhelming; long ranges show the last 30 days.
                days: min(range.rawValue, 30),
                now: now
            )
        }
        .scrollContentBackground(.hidden)
    }
}

private struct StatTile: View {
    let value: String
    let unit: String
    let title: String
    let symbolName: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbolName)
                .font(.title3)
                .foregroundStyle(tint)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title.bold())
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

private struct AdherenceChart: View {
    let days: [DayAdherence]
    let range: HistoryView.Range
    @State private var selectedDate: Date?

    private var selectedDay: DayAdherence? {
        guard let selectedDate else { return nil }
        if range.isWeekly {
            return days.last { $0.day <= selectedDate }
        }
        return days.first { Calendar.current.isDate($0.day, inSameDayAs: selectedDate) }
    }

    var body: some View {
        Chart {
            ForEach(days) { day in
                if let rate = day.rate {
                    BarMark(
                        x: .value("Day", day.day, unit: unit),
                        y: .value("Taken", rate * 100),
                        width: .ratio(range == .week ? 0.5 : 0.7)
                    )
                    .cornerRadius(4)
                    .foregroundStyle(Color.accentColor.gradient)
                    .opacity(selectedDay == nil || selectedDay?.day == day.day ? 1 : 0.35)
                    .accessibilityLabel(day.day.formatted(.dateTime.weekday(.wide).month().day()))
                    .accessibilityValue("\(day.taken) of \(day.scheduled) doses taken")
                }
            }

            if let selectedDay {
                RuleMark(x: .value("Selected", selectedDay.day, unit: unit))
                    .foregroundStyle(.secondary.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        tooltip(for: selectedDay)
                    }
            }
        }
        .chartYScale(domain: 0...100)
        .chartXScale(domain: xDomain)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine().foregroundStyle(.quaternary)
                AxisValueLabel {
                    if let percent = value.as(Int.self) { Text("\(percent)%") }
                }
            }
        }
        .chartXAxis {
            switch range {
            case .week:
                AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true) }
            case .month:
                AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true) }
            case .quarter:
                AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) }
            case .year:
                AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) }
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 200)
        .padding(.vertical, 8)
    }

    private var unit: Calendar.Component { range.isWeekly ? .weekOfYear : .day }

    private var xDomain: ClosedRange<Date> {
        let first = days.first?.day ?? .now
        let last = Calendar.current.date(byAdding: unit, value: 1, to: days.last?.day ?? .now) ?? .now
        return first...last
    }

    private func tooltip(for day: DayAdherence) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(range.isWeekly ? "Week of \(day.day.formatted(.dateTime.month().day()))" : day.day.formatted(.dateTime.weekday(.abbreviated).month().day()))
                .font(.caption.weight(.semibold))
            if day.scheduled == 0 {
                Text("Nothing scheduled").font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("\(day.taken) of \(day.scheduled) taken").font(.caption2)
                if day.skipped > 0 {
                    Text("\(day.skipped) skipped").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: .rect(cornerRadius: 10))
    }
}

/// Day-by-day log of taken, skipped and missed doses.
private struct DoseLogSections: View {
    struct Item: Identifiable {
        enum Kind { case taken, skipped, missed, asNeeded }

        let id: String
        let medication: Medication
        let kind: Kind
        let time: Date
        let scheduledDate: Date?
    }

    let medications: [Medication]
    let logs: [DoseLog]
    let days: Int
    let now: Date

    var body: some View {
        let groups = groupedItems()
        if groups.isEmpty {
            Section {
                Text("No doses logged in this period.")
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(groups, id: \.day) { group in
                Section(group.day.formatted(.dateTime.weekday(.wide).month().day())) {
                    ForEach(group.items) { item in
                        row(item)
                    }
                }
            }
        }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 12) {
            MedIcon(item.medication, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.medication.name).font(.subheadline.weight(.semibold))
                Text(detail(item)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Label(label(item.kind), systemImage: symbol(item.kind))
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color(item.kind))
        }
        .accessibilityElement(children: .combine)
    }

    private func groupedItems() -> [(day: Date, items: [Item])] {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) ?? now

        var items: [Item] = logs.compactMap { log in
            guard let medication = log.medication else { return nil }
            let anchor = log.scheduledDate ?? log.loggedAt
            guard anchor >= start else { return nil }
            let kind: Item.Kind = log.scheduledDate == nil ? .asNeeded : (log.status == .taken ? .taken : .skipped)
            return Item(id: log.id.uuidString, medication: medication, kind: kind, time: log.loggedAt, scheduledDate: log.scheduledDate)
        }

        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            for entry in DoseTimeline.entries(for: medications, on: day, now: now) where entry.status == .missed {
                items.append(Item(id: entry.id, medication: entry.medication, kind: .missed, time: entry.dose.scheduledDate, scheduledDate: entry.dose.scheduledDate))
            }
        }

        let grouped = Dictionary(grouping: items) { calendar.startOfDay(for: $0.scheduledDate ?? $0.time) }
        return grouped
            .map { (day: $0.key, items: $0.value.sorted { ($0.scheduledDate ?? $0.time) > ($1.scheduledDate ?? $1.time) }) }
            .sorted { $0.day > $1.day }
    }

    private func detail(_ item: Item) -> String {
        let time = item.time.formatted(date: .omitted, time: .shortened)
        switch item.kind {
        case .taken:
            let scheduled = item.scheduledDate?.formatted(date: .omitted, time: .shortened) ?? time
            return scheduled == time ? "At \(time)" : "At \(time) · due \(scheduled)"
        case .skipped: return "Due \(item.scheduledDate?.formatted(date: .omitted, time: .shortened) ?? time)"
        case .missed: return "Due \(time)"
        case .asNeeded: return "As needed · \(time)"
        }
    }

    private func label(_ kind: Item.Kind) -> String {
        switch kind {
        case .taken, .asNeeded: "Taken"
        case .skipped: "Skipped"
        case .missed: "Missed"
        }
    }

    private func symbol(_ kind: Item.Kind) -> String {
        switch kind {
        case .taken, .asNeeded: "checkmark.circle.fill"
        case .skipped: "forward.circle.fill"
        case .missed: "xmark.circle.fill"
        }
    }

    private func color(_ kind: Item.Kind) -> Color {
        switch kind {
        case .taken, .asNeeded: .green
        case .skipped: .secondary
        case .missed: .red
        }
    }
}
