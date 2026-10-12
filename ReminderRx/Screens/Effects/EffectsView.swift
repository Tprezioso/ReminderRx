//
//  EffectsView.swift
//  ReminderRx
//

import Charts
import ReminderRxKit
import SwiftData
import SwiftUI

/// Medication Effects: a Health metric over time, with each medication's start date marked,
/// daily adherence and journal mood underneath, and a before/after comparison.
/// Health data belongs to the device owner, so this always shows "Me".
struct EffectsView: View {
    enum Span: Int, CaseIterable, Identifiable {
        case threeMonths = 90, sixMonths = 180, year = 365
        var id: Self { self }
        var title: String {
            switch self {
            case .threeMonths: "3 Months"
            case .sixMonths: "6 Months"
            case .year: "1 Year"
            }
        }
    }

    enum LoadState { case loading, loaded, unavailable, failed(String) }

    @Query(sort: \Medication.name) private var allMedications: [Medication]
    @Query(sort: \SymptomEntry.day) private var journal: [SymptomEntry]
    @AppStorage("effectsMetric") private var metricRaw = HealthMetric.bloodPressure.rawValue
    @State private var selectedMedicationID: UUID?
    @State private var span: Span = .sixMonths
    @State private var points: [MetricPoint] = []
    @State private var state: LoadState = .loading
    @State private var selectedDate: Date?
    @State private var reportURL: URL?

    /// Preselects a medication when opened from its editor.
    var initialMedicationID: UUID?

    private let usesMetric = Locale.current.measurementSystem != .us

    private var metric: HealthMetric { HealthMetric(rawValue: metricRaw) ?? .bloodPressure }
    private var medications: [Medication] { allMedications.filter { $0.person == nil && !$0.schedule.isAsNeeded } }
    /// Defaults to the most recently started medication — usually the one in question.
    private var selectedMedication: Medication? {
        medications.first { $0.id == selectedMedicationID } ?? medications.max { $0.effectiveStartDate < $1.effectiveStartDate }
    }
    private var end: Date { .now }
    private var start: Date { Calendar.current.date(byAdding: .day, value: -(span.rawValue - 1), to: Calendar.current.startOfDay(for: end)) ?? end }

    var body: some View {
        List {
            Section {
                Picker("Measurement", selection: $metricRaw) {
                    ForEach(HealthMetric.allCases) { Label($0.title, systemImage: $0.symbolName).tag($0.rawValue) }
                }
                Picker("Compare around", selection: Binding($selectedMedicationID, default: selectedMedication?.id)) {
                    ForEach(medications) { medication in
                        Text("\(medication.name) · started \(medication.effectiveStartDate.formatted(.dateTime.month(.abbreviated).day().year()))")
                            .tag(UUID?.some(medication.id))
                    }
                }
                Picker("Period", selection: $span) {
                    ForEach(Span.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            switch state {
            case .loading:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .unavailable:
                Section {
                    ContentUnavailableView("Health data isn't available", systemImage: "heart.slash", description: Text("Medication Effects needs the Health app, which isn't available on this device."))
                }
            case .failed(let message):
                Section { Text(message).foregroundStyle(.secondary) }
            case .loaded where points.isEmpty:
                Section {
                    ContentUnavailableView {
                        Label("No \(metric.title.lowercased()) data", systemImage: metric.symbolName)
                    } description: {
                        Text("Readings from a connected device or added in the Health app appear here. If you have readings, check that Script Tracker can read \(metric.title) in Settings › Health › Data Access & Devices.")
                    }
                }
            case .loaded:
                Section {
                    EffectsCharts(
                        metric: metric,
                        points: points,
                        markers: markers,
                        adherence: adherence,
                        mood: mood,
                        start: start,
                        end: end,
                        usesMetric: usesMetric,
                        selectedDate: $selectedDate
                    )
                    .padding(.vertical, 8)
                } footer: {
                    Text("Dashed lines mark when each medication started. The strip below shows doses taken each day\(mood.isEmpty ? "" : ", and your journal mood").")
                }

                Section {
                    BeforeAfterSummary(comparison: comparison, metric: metric, medication: selectedMedication, usesMetric: usesMetric)
                } footer: {
                    Text("This shows patterns over time, not cause and effect. Talk with your doctor before changing how you take any medication.")
                }
            }
        }
        .navigationTitle("Medication Effects")
        .toolbar {
            if let reportURL {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: reportURL) { Label("Share", systemImage: "square.and.arrow.up") }
                }
            }
        }
        .onAppear { if selectedMedicationID == nil { selectedMedicationID = initialMedicationID } }
        .task(id: "\(metricRaw)-\(span.rawValue)-\(selectedMedication?.id.uuidString ?? "")") { await load() }
    }

    // MARK: - Data

    private var provider: HealthMetricsProviding {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-mockHealth") {
            return SampleHealthMetrics(pivot: selectedMedication?.effectiveStartDate ?? .now)
        }
        #endif
        return HealthMetricsService()
    }

    private func load() async {
        #if !DEBUG
        guard HealthMetricsService.isAvailable else { state = .unavailable; return }
        #endif
        state = .loading
        do {
            try await provider.requestAccess(to: metric)
            points = try await provider.points(for: metric, from: start, to: end, usesMetric: usesMetric)
            state = .loaded
            reportURL = points.isEmpty ? nil : try? renderReport()
        } catch {
            state = .failed("Couldn't read Health data: \(error.localizedDescription)")
        }
    }

    private var markers: [EffectsCharts.Marker] {
        medications.compactMap { medication in
            let date = medication.effectiveStartDate
            guard date >= start, date <= end else { return nil }
            return .init(name: medication.name, date: date, color: medication.color.color, isSelected: medication.id == selectedMedication?.id)
        }
    }

    private var adherence: [DayAdherence] {
        let snapshots = allMedications.filter { $0.person == nil }.map(\.snapshot)
        let logs = allMedications.filter { $0.person == nil }.flatMap { $0.doses ?? [] }.compactMap(\.snapshot)
        return AdherenceCalculator().lastDays(span.rawValue, medications: snapshots, logs: logs, now: end)
    }

    private var mood: [SymptomEntry] {
        journal.filter { $0.person == nil && $0.day >= start }
    }

    private var comparison: BeforeAfter? {
        guard let medication = selectedMedication else { return nil }
        return EffectsAnalysis.beforeAfter(points, pivot: medication.effectiveStartDate)
    }

    private func renderReport() throws -> URL {
        let page = AnyView(
            VStack(alignment: .leading, spacing: 18) {
                ReportSection(metric.title) {
                    EffectsCharts(metric: metric, points: points, markers: markers, adherence: adherence, mood: mood,
                                  start: start, end: end, usesMetric: usesMetric, selectedDate: .constant(nil), isPrinted: true)
                }
                BeforeAfterSummary(comparison: comparison, metric: metric, medication: selectedMedication, usesMetric: usesMetric)
                Text("Patterns over time, not cause and effect. Readings from Apple Health.")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        )
        return try ReportPDFRenderer.render(
            header: ReportHeader(heading: "Medication Effects", title: metric.title, start: start, end: end),
            pages: [page]
        )
    }
}

private extension Binding where Value == UUID? {
    /// Shows `fallback` as selected until the person picks something.
    init(_ source: Binding<UUID?>, default fallback: UUID?) {
        self.init(get: { source.wrappedValue ?? fallback }, set: { source.wrappedValue = $0 })
    }
}

// MARK: - Charts

struct EffectsCharts: View {
    struct Marker: Identifiable {
        var name: String
        var date: Date
        var color: Color
        var isSelected: Bool
        var id: String { name + date.description }
    }

    let metric: HealthMetric
    let points: [MetricPoint]
    let markers: [Marker]
    let adherence: [DayAdherence]
    let mood: [SymptomEntry]
    let start: Date
    let end: Date
    let usesMetric: Bool
    @Binding var selectedDate: Date?
    var isPrinted = false

    private static let axisLabelWidth: CGFloat = 30
    private static let axisSpacing: CGFloat = 6
    private static var axisInset: CGFloat { axisLabelWidth + axisSpacing }

    private var domain: ClosedRange<Date> { Calendar.current.startOfDay(for: start)...end }

    private var selectedPoint: MetricPoint? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.day.timeIntervalSince(selectedDate)) < abs($1.day.timeIntervalSince(selectedDate)) }
    }

    /// Trailing 7-day average at each reading.
    private var smoothed: [MetricPoint] {
        points.map { point in
            let window = points.filter { $0.day <= point.day && point.day.timeIntervalSince($0.day) < 7 * 86_400 }
            let secondaries = window.compactMap(\.secondary)
            return MetricPoint(
                day: point.day,
                value: window.map(\.value).reduce(0, +) / Double(window.count),
                secondary: secondaries.isEmpty ? nil : secondaries.reduce(0, +) / Double(secondaries.count)
            )
        }
    }

    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.value) + points.compactMap(\.secondary)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max((high - low) * 0.15, 1)
        return (low - pad)...(high + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Chart {
                // Raw readings as faint dots, a 7-day average as the line.
                ForEach(points) { point in
                    PointMark(x: .value("Day", point.day, unit: .day), y: .value(metric.title, point.value))
                        .foregroundStyle(Color.pink.opacity(0.25))
                        .symbolSize(isPrinted ? 6 : 12)
                    if let secondary = point.secondary {
                        PointMark(x: .value("Day", point.day, unit: .day), y: .value(metric.title, secondary))
                            .foregroundStyle(Color.purple.opacity(0.25))
                            .symbolSize(isPrinted ? 6 : 12)
                    }
                }
                ForEach(smoothed) { point in
                    LineMark(x: .value("Day", point.day, unit: .day), y: .value(metric.title, point.value), series: .value("Series", "primary"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.pink)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    if let secondary = point.secondary {
                        LineMark(x: .value("Day", point.day, unit: .day), y: .value(metric.title, secondary), series: .value("Series", "secondary"))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Color.purple)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                    }
                }
                ForEach(markers) { marker in
                    RuleMark(x: .value("Started", marker.date, unit: .day))
                        .foregroundStyle(marker.color.opacity(marker.isSelected ? 0.9 : 0.4))
                        .lineStyle(StrokeStyle(lineWidth: marker.isSelected ? 2 : 1, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            if marker.isSelected || markers.count <= 3 {
                                Text(marker.name)
                                    .font(.system(size: isPrinted ? 8 : 11, weight: .semibold))
                                    .foregroundStyle(marker.color)
                            }
                        }
                }
                if let selectedPoint {
                    RuleMark(x: .value("Selected", selectedPoint.day, unit: .day))
                        .foregroundStyle(.secondary.opacity(0.3))
                    PointMark(x: .value("Day", selectedPoint.day, unit: .day), y: .value(metric.title, selectedPoint.value))
                        .foregroundStyle(.pink)
                }
            }
            .chartXScale(domain: domain)
            .chartYScale(domain: yDomain)
            .chartXSelection(value: $selectedDate)
            .chartXAxis(.hidden)
            .chartYAxis {
                // Fixed-width labels, so the strips below can reserve the same space and line up by date.
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel(horizontalSpacing: Self.axisSpacing) {
                        Text(value.as(Double.self).map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "")
                            .frame(width: Self.axisLabelWidth, alignment: .leading)
                    }
                }
            }
            .frame(height: isPrinted ? 200 : 220)

            Text("Doses taken").font(.caption2).foregroundStyle(.secondary)
            Chart(adherence) { day in
                if let rate = day.rate {
                    BarMark(x: .value("Day", day.day, unit: .day), y: .value("Taken", 1))
                        .foregroundStyle(Theme.adherenceColor(rate))
                }
            }
            .chartXScale(domain: domain)
            .chartYAxis(.hidden)
            .chartXAxis(.hidden)
            .frame(height: 14)
            .padding(.trailing, Self.axisInset)

            if !mood.isEmpty {
                Text("Mood").font(.caption2).foregroundStyle(.secondary)
                Chart(mood) { entry in
                    LineMark(x: .value("Day", entry.day, unit: .day), y: .value("Mood", entry.mood))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(.purple.opacity(0.7))
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: 1...5)
                .chartYAxis(.hidden)
                .chartXAxis(.hidden)
                .frame(height: 36)
                .padding(.trailing, Self.axisInset)
            }

            Chart { RuleMark(y: .value("Axis", 0)).foregroundStyle(.clear) }
                .chartXScale(domain: domain)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis(.hidden)
                .frame(height: 18)
                .padding(.trailing, Self.axisInset)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            if let point = selectedPoint {
                Text(metric.format(point.value, secondary: point.secondary, usesMetric: usesMetric)).font(.title2.bold())
                Text(metric.unit(usesMetric: usesMetric)).foregroundStyle(.secondary)
                Spacer()
                Text(point.day.formatted(.dateTime.weekday(.abbreviated).month().day())).font(.subheadline).foregroundStyle(.secondary)
            } else if let latest = points.last {
                Text(metric.format(latest.value, secondary: latest.secondary, usesMetric: usesMetric)).font(.title2.bold())
                Text(metric.unit(usesMetric: usesMetric)).foregroundStyle(.secondary)
                Spacer()
                Text("Latest").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .font(isPrinted ? .system(size: 12) : .body)
    }
}

struct BeforeAfterSummary: View {
    let comparison: BeforeAfter?
    let metric: HealthMetric
    let medication: Medication?
    let usesMetric: Bool

    var body: some View {
        if let comparison, let medication {
            let unit = metric.unit(usesMetric: usesMetric)
            HStack(spacing: 14) {
                column("\(comparison.windowDays) days before", comparison.before, comparison.beforeSecondary, comparison.beforeCount)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                column("\(comparison.windowDays) days after", comparison.after, comparison.afterSecondary, comparison.afterCount)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Text("Average \(metric.format(comparison.before, secondary: comparison.beforeSecondary, usesMetric: usesMetric)) \(unit) before \(medication.name) → \(metric.format(comparison.after, secondary: comparison.afterSecondary, usesMetric: usesMetric)) \(unit) after.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else if let medication {
            Text("Not enough \(metric.title.lowercased()) readings in the 30 days on each side of \(medication.name)'s start date to compare.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func column(_ title: String, _ value: Double, _ secondary: Double?, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(metric.format(value, secondary: secondary, usesMetric: usesMetric)).font(.title3.bold())
            Text("\(count) readings").font(.caption2).foregroundStyle(.secondary)
        }
    }
}
