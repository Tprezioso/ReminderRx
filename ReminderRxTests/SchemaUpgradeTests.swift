//
//  SchemaUpgradeTests.swift
//  ReminderRxTests
//

import Foundation
import ReminderRxKit
import SwiftData
import Testing

/// The stored properties of the 2.0 models, frozen so the 2.0 → 2.1 upgrade can be tested.
/// Entity names come from the class names, so they match the real `Medication` and `DoseLog`.
private enum Store20 {
    @Model final class Medication {
        var id: UUID = UUID()
        var name: String = ""
        var dosage: String = ""
        var formRaw: String = "tablet"
        var colorRaw: String = "blue"
        var symbolName: String = "pills.fill"
        var notes: String = ""
        var scheduleData: Data = Data()
        var remindersEnabled: Bool = true
        var tracksSupply: Bool = true
        var pillsRemaining: Int = 0
        var quantityPerFill: Int = 30
        var refillsRemaining: Int = 0
        var lowSupplyThreshold: Int = 7
        var createdAt: Date = Date()
        var archivedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \DoseLog.medication)
        var doses: [DoseLog]? = []

        init(id: UUID, name: String, scheduleData: Data, pillsRemaining: Int) {
            self.id = id
            self.name = name
            self.scheduleData = scheduleData
            self.pillsRemaining = pillsRemaining
        }
    }

    @Model final class DoseLog {
        var id: UUID = UUID()
        var scheduledDate: Date?
        var loggedAt: Date = Date()
        var statusRaw: String = "taken"
        var quantity: Int = 1
        var medication: Medication?

        init(scheduledDate: Date?) {
            self.scheduledDate = scheduledDate
        }
    }
}

@MainActor
@Suite struct SchemaUpgradeTests {
    @Test func storeFrom20OpensIn21WithDataIntact() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "default.store")

        let medicationID = UUID()
        let scheduled = Date(timeIntervalSinceReferenceDate: 800_000_000)
        do {
            let schema = Schema([Store20.Medication.self, Store20.DoseLog.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let schedule = try JSONEncoder().encode(Schedule.default)
            let medication = Store20.Medication(id: medicationID, name: "Lisinopril", scheduleData: schedule, pillsRemaining: 24)
            container.mainContext.insert(medication)
            let log = Store20.DoseLog(scheduledDate: scheduled)
            container.mainContext.insert(log)
            log.medication = medication
            try container.mainContext.save()
        }

        let container = try ModelContainer(
            for: SharedStore.schema,
            configurations: ModelConfiguration(schema: SharedStore.schema, url: url)
        )
        let context = container.mainContext
        let medication = try #require(try context.fetch(FetchDescriptor<Medication>()).first)
        #expect(medication.id == medicationID)
        #expect(medication.name == "Lisinopril")
        #expect(medication.pillsRemaining == 24)
        #expect(medication.schedule == .default)
        #expect(medication.doses?.first?.scheduledDate == scheduled)
        // New in 2.1: defaults for existing rows.
        #expect(medication.person == nil)
        #expect(medication.startedAt == nil)
        #expect(medication.effectiveStartDate == medication.createdAt)

        // The new models work in the upgraded store.
        let mom = Person(name: "Mom", color: .pink)
        context.insert(mom)
        medication.person = mom
        let entry = SymptomEntry(day: .now, mood: 4, tags: ["Headache"])
        context.insert(entry)
        entry.person = mom
        try context.save()
        #expect(mom.medications?.count == 1)
        #expect(try context.fetch(FetchDescriptor<SymptomEntry>()).first?.tags == ["Headache"])
    }
}
