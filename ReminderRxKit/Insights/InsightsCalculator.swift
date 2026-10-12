//
//  InsightsCalculator.swift
//  ReminderRxKit
//

import Foundation

/// A plain-language observation about someone's adherence.
public struct Insight: Identifiable, Hashable, Sendable {
    public enum Tone: Sendable { case positive, neutral, attention }

    public var id: String
    public var title: String
    public var detail: String
    public var symbolName: String
    public var tone: Tone

    public init(id: String, title: String, detail: String, symbolName: String, tone: Tone) {
        self.id = id
        self.title = title
        self.detail = detail
        self.symbolName = symbolName
        self.tone = tone
    }
}

/// Adherence for one slice of doses (a medication, a time of day, a weekday).
public struct AdherenceSlice: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var taken: Int
    public var scheduled: Int
    public var rate: Double { scheduled == 0 ? 0 : Double(taken) / Double(scheduled) }
}

public struct InsightsReport: Sendable {
    public var insights: [Insight]
    public var byMedication: [AdherenceSlice]
    public var byTimeOfDay: [AdherenceSlice]
}

/// Turns dose records into insights. Only scheduled doses count; as-needed doses have no target.
public enum InsightsCalculator {
    /// Differences smaller than this (in percentage points) aren't worth calling out.
    static let notableGap = 0.1
    /// Below this many scheduled doses, a slice is too small to draw conclusions from.
    static let minimumDoses = 5

    public static func report(current: [DoseRecord], previous: [DoseRecord], calendar: Calendar = .current) -> InsightsReport {
        let scheduled = current.filter { $0.status != .asNeeded }
        let byMedication = slices(scheduled, key: { $0.medicationName }, title: { $0 })
            .sorted { ($0.rate, $0.title) < ($1.rate, $1.title) }
        let byPeriod = DayPeriod.allCases.compactMap { period -> AdherenceSlice? in
            let doses = scheduled.filter { $0.scheduledDate.map { DayPeriod($0, calendar: calendar) } == period }
            guard !doses.isEmpty else { return nil }
            return AdherenceSlice(id: period.title, title: period.title, taken: doses.count { $0.status == .taken }, scheduled: doses.count)
        }
        let byWeekday = slices(
            scheduled,
            key: { record in record.scheduledDate.map { String(calendar.component(.weekday, from: $0)) } ?? "" },
            title: { calendar.weekdaySymbols[(Int($0) ?? 1) - 1] }
        )

        var insights: [Insight] = []
        if let trend = trend(current: scheduled, previous: previous.filter { $0.status != .asNeeded }) { insights.append(trend) }
        if let missed = mostMissed(byMedication, records: scheduled) { insights.append(missed) }
        if let period = gapInsight(byPeriod, id: "period", noun: "doses", symbol: "clock.fill") { insights.append(period) }
        if let weekday = gapInsight(byWeekday, id: "weekday", noun: "", symbol: "calendar") { insights.append(weekday) }
        if insights.isEmpty, !scheduled.isEmpty, scheduled.allSatisfy({ $0.status == .taken }) {
            insights.append(Insight(id: "perfect", title: "Every dose taken", detail: "Not a single missed or skipped dose in this period.", symbolName: "star.fill", tone: .positive))
        }
        return InsightsReport(insights: insights, byMedication: byMedication, byTimeOfDay: byPeriod)
    }

    private static func slices(_ records: [DoseRecord], key: (DoseRecord) -> String, title: (String) -> String) -> [AdherenceSlice] {
        // Sorted by key so ties between slices resolve the same way every time.
        Dictionary(grouping: records, by: key).map { key, doses in
            AdherenceSlice(id: key, title: title(key), taken: doses.count { $0.status == .taken }, scheduled: doses.count)
        }
        .sorted { $0.id < $1.id }
    }

    private static func rate(_ records: [DoseRecord]) -> Double? {
        records.isEmpty ? nil : Double(records.count { $0.status == .taken }) / Double(records.count)
    }

    private static func trend(current: [DoseRecord], previous: [DoseRecord]) -> Insight? {
        guard current.count >= minimumDoses, previous.count >= minimumDoses,
              let now = rate(current), let before = rate(previous) else { return nil }
        let points = Int(((now - before) * 100).rounded())
        guard abs(points) >= 3 else {
            return Insight(id: "trend", title: "Holding steady", detail: "About the same as the period before: \(percent(now)) of doses taken.", symbolName: "equal.circle.fill", tone: .neutral)
        }
        return points > 0
            ? Insight(id: "trend", title: "Up \(points) points", detail: "\(percent(now)) of doses taken, up from \(percent(before)) the period before.", symbolName: "arrow.up.right.circle.fill", tone: .positive)
            : Insight(id: "trend", title: "Down \(-points) points", detail: "\(percent(now)) of doses taken, down from \(percent(before)) the period before.", symbolName: "arrow.down.right.circle.fill", tone: .attention)
    }

    private static func mostMissed(_ slices: [AdherenceSlice], records: [DoseRecord]) -> Insight? {
        let missedByName = Dictionary(grouping: records.filter { $0.status == .missed }, by: \.medicationName).mapValues(\.count)
        guard let (name, missed) = missedByName.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), missed > 0,
              let slice = slices.first(where: { $0.title == name }) else { return nil }
        return Insight(
            id: "most-missed",
            title: "\(name) is missed most",
            detail: "\(missed) missed dose\(missed == 1 ? "" : "s") — \(percent(slice.rate)) taken. A reminder at a different time might help.",
            symbolName: "exclamationmark.circle.fill",
            tone: .attention
        )
    }

    /// Calls out the weakest slice when it trails the strongest by a notable margin.
    private static func gapInsight(_ slices: [AdherenceSlice], id: String, noun: String, symbol: String) -> Insight? {
        let eligible = slices.filter { $0.scheduled >= minimumDoses }
        guard eligible.count >= 2,
              let best = eligible.max(by: { $0.rate < $1.rate }),
              let worst = eligible.min(by: { $0.rate < $1.rate }),
              best.rate - worst.rate >= notableGap else { return nil }
        let subject = noun.isEmpty ? "\(worst.title)s" : "\(worst.title) \(noun)"
        return Insight(
            id: id,
            title: "\(subject) are hardest",
            detail: "\(percent(worst.rate)) taken, compared with \(percent(best.rate)) for \(noun.isEmpty ? "\(best.title)s" : best.title.lowercased()).",
            symbolName: symbol,
            tone: .attention
        )
    }

    private static func percent(_ rate: Double) -> String {
        rate.formatted(.percent.precision(.fractionLength(0)))
    }
}
