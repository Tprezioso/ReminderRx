//
//  ReportTests.swift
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

private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
}

private func medication(
    _ name: String,
    times: [DoseTime],
    frequency: Schedule.Frequency = .daily,
    from start: Date,
    logs: [ReportLog]
) -> ReportMedication {
    let id = UUID()
    let schedule = Schedule(frequency: frequency, times: times)
    return ReportMedication(
        id: id, name: name, dosage: "10 mg", form: .tablet, personName: "Me", schedule: schedule,
        startedAt: start, archivedAt: nil, tracksSupply: true, pillsRemaining: 20, daysOfSupplyLeft: 20,
        snapshot: MedicationSnapshot(id: id, schedule: schedule, activeFrom: start), logs: logs
    )
}

@Suite struct ReportBuilderTests {
    let scheduler = DoseScheduler(calendar: calendar)

    @Test func classifiesTakenSkippedMissedAndAsNeeded() {
        let lisinopril = medication("Lisinopril", times: [DoseTime(hour: 8, minute: 0)], from: date(1, 0), logs: [
            ReportLog(scheduledDate: date(1, 8), loggedAt: date(1, 8, 5), status: .taken, quantity: 1),
            ReportLog(scheduledDate: date(2, 8), loggedAt: date(2, 9), status: .skipped, quantity: 1),
            // March 3 has no log: missed.
        ])
        let albuterol = medication("Albuterol", times: [], frequency: .asNeeded, from: date(1, 0), logs: [
            ReportLog(scheduledDate: nil, loggedAt: date(2, 15), status: .taken, quantity: 2),
        ])

        let records = ReportBuilder.records(for: [lisinopril, albuterol], from: date(1, 0), to: date(3, 23), now: date(3, 23), scheduler: scheduler)
        #expect(records.map(\.status) == [.taken, .skipped, .asNeeded, .missed])
        #expect(records[2].quantity == 2)
        #expect(records[2].unit == "tablets")
    }

    @Test func dosesStillDueAreNotMissed() {
        let med = medication("Metformin", times: [DoseTime(hour: 20, minute: 0)], from: date(1, 0), logs: [])
        // 9 PM: the 8 PM dose is within the 2-hour due window.
        let records = ReportBuilder.records(for: [med], from: date(5, 0), to: date(5, 21), now: date(5, 21), scheduler: scheduler)
        #expect(records.isEmpty)
    }

    @Test func doesNotCountDaysBeforeTheMedicationStarted() {
        let med = medication("Atorvastatin", times: [DoseTime(hour: 22, minute: 0)], from: date(10, 12), logs: [])
        let records = ReportBuilder.records(for: [med], from: date(1, 0), to: date(12, 23, 59), now: date(13, 9), scheduler: scheduler)
        #expect(records.count == 3) // March 10, 11 and 12, all missed
    }

    @Test func summaryRowsCountPerMedication() {
        let med = medication("Lisinopril", times: [DoseTime(hour: 8, minute: 0)], from: date(1, 0), logs: [
            ReportLog(scheduledDate: date(6, 8), loggedAt: date(6, 8), status: .taken, quantity: 1),
            ReportLog(scheduledDate: date(7, 8), loggedAt: date(7, 8), status: .taken, quantity: 1),
        ])
        let summary = ReportBuilder.summary(title: "Me", medications: [med], days: 3, now: date(7, 12), scheduler: scheduler)
        let row = try! #require(summary.rows.first)
        #expect(row.taken == 2)
        #expect(row.missed == 1) // March 5
        #expect(summary.exceptions.count == 1)
        #expect(summary.days.count == 3)
    }
}

@Suite struct CSVExporterTests {
    @Test func escapesFieldsThatNeedQuoting() {
        #expect(CSVExporter.escape("Lisinopril") == "Lisinopril")
        #expect(CSVExporter.escape("Vitamin D, 2000 IU") == "\"Vitamin D, 2000 IU\"")
        #expect(CSVExporter.escape("Take \"with food\"") == "\"Take \"\"with food\"\"\"")
        #expect(CSVExporter.escape("two\nlines") == "\"two\nlines\"")
    }

    @Test func writesHeaderAndRows() {
        let record = DoseRecord(
            medicationID: UUID(), medicationName: "Vitamin D, 2000 IU", dosage: "1 capsule", personName: "Mom",
            scheduledDate: date(4, 8, 30), loggedAt: date(4, 8, 41), quantity: 1, unit: "capsule", status: .taken
        )
        let lines = CSVExporter.csv([record], calendar: calendar).components(separatedBy: "\r\n")
        #expect(lines[0] == "Date,Scheduled,Medication,Strength,Person,Amount,Status,Logged At")
        #expect(lines[1] == "2026-03-04,08:30,\"Vitamin D, 2000 IU\",1 capsule,Mom,1 capsule,Taken,2026-03-04 08:41")
        #expect(lines.count == 3) // trailing CRLF
    }
}
