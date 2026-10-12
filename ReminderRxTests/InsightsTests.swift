//
//  InsightsTests.swift
//  ReminderRxTests
//

import Foundation
import ReminderRxKit
import Testing

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

/// March 2026: the 2nd is a Monday.
private func record(_ name: String, day: Int, hour: Int, _ status: DoseRecord.Status) -> DoseRecord {
    let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
    return DoseRecord(medicationID: UUID(), medicationName: name, dosage: "", personName: "Me",
                      scheduledDate: date, loggedAt: status == .missed ? nil : date, quantity: 1, unit: "tablet", status: status)
}

@Suite struct InsightsCalculatorTests {
    @Test func flagsMostMissedMedicationAndWeakTimeOfDay() {
        var current: [DoseRecord] = []
        for day in 1...14 {
            current.append(record("Lisinopril", day: day, hour: 8, .taken))
            // Evening statin missed every other day.
            current.append(record("Atorvastatin", day: day, hour: 21, day.isMultiple(of: 2) ? .missed : .taken))
        }
        let report = InsightsCalculator.report(current: current, previous: [], calendar: calendar)
        let ids = report.insights.map(\.id)
        #expect(ids.contains("most-missed"))
        #expect(report.insights.first { $0.id == "most-missed" }?.title == "Atorvastatin is missed most")
        #expect(report.insights.first { $0.id == "period" }?.title == "Night doses are hardest")
        #expect(report.byMedication.first?.title == "Atorvastatin")
        #expect(report.byMedication.first?.taken == 7)
        #expect(!ids.contains("trend")) // no previous period
    }

    @Test func reportsTrendAgainstPreviousPeriod() {
        let previous = (1...10).map { record("Lisinopril", day: $0, hour: 8, $0 <= 6 ? .taken : .missed) }
        let current = (11...20).map { record("Lisinopril", day: $0, hour: 8, $0 == 20 ? .missed : .taken) }
        let trend = InsightsCalculator.report(current: current, previous: previous, calendar: calendar).insights.first { $0.id == "trend" }
        #expect(trend?.title == "Up 30 points")
        #expect(trend?.tone == .positive)
    }

    @Test func perfectPeriodGetsAPositiveNote() {
        let current = (1...7).map { record("Lisinopril", day: $0, hour: 8, .taken) }
        let report = InsightsCalculator.report(current: current, previous: [], calendar: calendar)
        #expect(report.insights.map(\.id) == ["perfect"])
    }

    @Test func smallSlicesAreIgnored() {
        // Two weekend misses out of very few doses shouldn't produce a weekday insight.
        let current = [record("A", day: 7, hour: 8, .missed), record("A", day: 9, hour: 8, .taken)]
        #expect(!InsightsCalculator.report(current: current, previous: [], calendar: calendar).insights.contains { $0.id == "weekday" })
    }
}
