//
//  Report.swift
//  ReminderRxKit
//

import Foundation

/// A medication and its logs as plain values, so reports can be built and tested without SwiftData.
public struct ReportMedication: Sendable, Hashable {
    public var id: UUID
    public var name: String
    public var dosage: String
    public var form: MedicationForm
    public var personName: String
    public var schedule: Schedule
    public var startedAt: Date
    public var archivedAt: Date?
    public var tracksSupply: Bool
    public var pillsRemaining: Int
    public var daysOfSupplyLeft: Int?
    public var snapshot: MedicationSnapshot
    public var logs: [ReportLog]

    public init(id: UUID, name: String, dosage: String, form: MedicationForm, personName: String, schedule: Schedule,
                startedAt: Date, archivedAt: Date?, tracksSupply: Bool, pillsRemaining: Int, daysOfSupplyLeft: Int?,
                snapshot: MedicationSnapshot, logs: [ReportLog]) {
        self.id = id
        self.name = name
        self.dosage = dosage
        self.form = form
        self.personName = personName
        self.schedule = schedule
        self.startedAt = startedAt
        self.archivedAt = archivedAt
        self.tracksSupply = tracksSupply
        self.pillsRemaining = pillsRemaining
        self.daysOfSupplyLeft = daysOfSupplyLeft
        self.snapshot = snapshot
        self.logs = logs
    }
}

public struct ReportLog: Sendable, Hashable {
    public var scheduledDate: Date?
    public var loggedAt: Date
    public var status: DoseLogStatus
    public var quantity: Int

    public init(scheduledDate: Date?, loggedAt: Date, status: DoseLogStatus, quantity: Int) {
        self.scheduledDate = scheduledDate
        self.loggedAt = loggedAt
        self.status = status
        self.quantity = quantity
    }
}

extension Medication {
    @MainActor
    public func reportValue(meName: String = "Me") -> ReportMedication {
        ReportMedication(
            id: id, name: name, dosage: dosage, form: form, personName: person?.name ?? meName,
            schedule: schedule, startedAt: effectiveStartDate, archivedAt: archivedAt,
            tracksSupply: tracksSupply, pillsRemaining: pillsRemaining, daysOfSupplyLeft: daysOfSupplyLeft,
            snapshot: snapshot,
            logs: (doses ?? []).map { ReportLog(scheduledDate: $0.scheduledDate, loggedAt: $0.loggedAt, status: $0.status, quantity: $0.quantity) }
        )
    }
}

/// One dose in a report or export: scheduled (taken, skipped or missed) or an as-needed dose.
public struct DoseRecord: Sendable, Hashable {
    public enum Status: String, Sendable {
        case taken = "Taken", skipped = "Skipped", missed = "Missed", asNeeded = "As needed"
    }

    public var medicationID: UUID
    public var medicationName: String
    public var dosage: String
    public var personName: String
    public var scheduledDate: Date?
    public var loggedAt: Date?
    public var quantity: Int
    public var unit: String
    public var status: Status

    public var date: Date { scheduledDate ?? loggedAt ?? .distantPast }

    public init(medicationID: UUID, medicationName: String, dosage: String, personName: String, scheduledDate: Date?,
                loggedAt: Date?, quantity: Int, unit: String, status: Status) {
        self.medicationID = medicationID
        self.medicationName = medicationName
        self.dosage = dosage
        self.personName = personName
        self.scheduledDate = scheduledDate
        self.loggedAt = loggedAt
        self.quantity = quantity
        self.unit = unit
        self.status = status
    }
}

/// Per-medication adherence over the report period.
public struct MedicationReportRow: Sendable, Hashable, Identifiable {
    public var medication: ReportMedication
    public var taken: Int
    public var skipped: Int
    public var missed: Int
    public var asNeeded: Int

    public var id: UUID { medication.id }
    public var scheduled: Int { taken + skipped + missed }
    public var rate: Double? { scheduled == 0 ? nil : Double(taken) / Double(scheduled) }
}

public struct ReportSummary: Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var generatedAt: Date
    public var days: [DayAdherence]
    public var overallRate: Double?
    public var currentStreak: Int
    public var rows: [MedicationReportRow]
    public var records: [DoseRecord]

    /// Missed and skipped doses, newest first — what a doctor usually asks about.
    public var exceptions: [DoseRecord] {
        records.filter { $0.status == .missed || $0.status == .skipped }.sorted { $0.date > $1.date }
    }
}

public enum ReportBuilder {
    /// Every dose that has resolved in `[start, end]`: taken, skipped, missed (past the due window),
    /// plus as-needed doses. Doses still due or upcoming are left out.
    public static func records(
        for medications: [ReportMedication],
        from start: Date,
        to end: Date,
        now: Date,
        scheduler: DoseScheduler = DoseScheduler()
    ) -> [DoseRecord] {
        let calendar = scheduler.calendar
        let firstDay = calendar.startOfDay(for: start)
        let lastDay = calendar.startOfDay(for: min(end, now))
        var records: [DoseRecord] = []

        for medication in medications {
            var logsByDate: [Date: ReportLog] = [:]
            for log in medication.logs {
                if let scheduled = log.scheduledDate { logsByDate[scheduled] = log }
            }
            func record(_ status: DoseRecord.Status, scheduled: Date?, loggedAt: Date?, quantity: Int) -> DoseRecord {
                DoseRecord(
                    medicationID: medication.id, medicationName: medication.name, dosage: medication.dosage,
                    personName: medication.personName, scheduledDate: scheduled, loggedAt: loggedAt,
                    quantity: quantity, unit: medication.form.unitName(for: quantity), status: status
                )
            }

            var day = firstDay
            while day <= lastDay {
                for dose in scheduler.doses(for: medication.snapshot, on: day)
                where dose.scheduledDate >= start && dose.scheduledDate <= end {
                    let log = logsByDate[dose.scheduledDate]
                    switch log?.status {
                    case .taken:
                        records.append(record(.taken, scheduled: dose.scheduledDate, loggedAt: log?.loggedAt, quantity: log?.quantity ?? dose.quantity))
                    case .skipped:
                        records.append(record(.skipped, scheduled: dose.scheduledDate, loggedAt: log?.loggedAt, quantity: dose.quantity))
                    case nil:
                        if now.timeIntervalSince(dose.scheduledDate) > DoseTimeline.dueWindow {
                            records.append(record(.missed, scheduled: dose.scheduledDate, loggedAt: nil, quantity: dose.quantity))
                        }
                    }
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }

            for log in medication.logs where log.scheduledDate == nil && log.loggedAt >= start && log.loggedAt <= end {
                records.append(record(.asNeeded, scheduled: nil, loggedAt: log.loggedAt, quantity: log.quantity))
            }
        }
        return records.sorted { ($0.date, $0.medicationName) < ($1.date, $1.medicationName) }
    }

    /// A report covering the last `days` days up to `now`.
    public static func summary(
        title: String,
        medications: [ReportMedication],
        days: Int,
        now: Date,
        scheduler: DoseScheduler = DoseScheduler()
    ) -> ReportSummary {
        let calendar = scheduler.calendar
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) ?? now
        let records = records(for: medications, from: start, to: now, now: now, scheduler: scheduler)

        let snapshots = medications.map(\.snapshot)
        let logs = medications.flatMap { medication in
            medication.logs.map { LogSnapshot(medicationID: medication.id, scheduledDate: $0.scheduledDate, status: $0.status) }
        }
        let calculator = AdherenceCalculator(scheduler: scheduler)

        let rows = medications.map { medication in
            let mine = records.filter { $0.medicationID == medication.id }
            return MedicationReportRow(
                medication: medication,
                taken: mine.count { $0.status == .taken },
                skipped: mine.count { $0.status == .skipped },
                missed: mine.count { $0.status == .missed },
                asNeeded: mine.count { $0.status == .asNeeded }
            )
        }
        .sorted { $0.medication.name.localizedStandardCompare($1.medication.name) == .orderedAscending }

        return ReportSummary(
            title: title,
            start: start,
            end: now,
            generatedAt: now,
            days: calculator.lastDays(days, medications: snapshots, logs: logs, now: now),
            overallRate: calculator.rate(lastDays: days, medications: snapshots, logs: logs, now: now),
            currentStreak: calculator.currentStreak(medications: snapshots, logs: logs, now: now),
            rows: rows,
            records: records
        )
    }
}
