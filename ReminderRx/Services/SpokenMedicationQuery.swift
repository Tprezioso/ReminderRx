//
//  SpokenMedicationQuery.swift
//  ReminderRx
//

import AppIntents
import ReminderRxKit

/// Looks up medications through the shared `MedicationQuery`.
struct SpokenMedicationQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [SpokenMedication] {
        try await MedicationQuery().entities(for: identifiers).map(SpokenMedication.init)
    }

    func entities(matching string: String) async throws -> [SpokenMedication] {
        try await MedicationQuery().entities(matching: string).map(SpokenMedication.init)
    }

    func suggestedEntities() async throws -> [SpokenMedication] {
        try await MedicationQuery().suggestedEntities().map(SpokenMedication.init)
    }
}
