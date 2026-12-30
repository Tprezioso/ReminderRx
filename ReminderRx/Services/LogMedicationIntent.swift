//
//  LogMedicationIntent.swift
//  ReminderRx
//

import AppIntents
import ReminderRxKit

/// Logs a medication named in a Siri phrase, using the same logic as `MarkDoseTakenIntent`.
struct LogMedicationIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Medication"
    static let description = IntentDescription("Logs the next dose of a medication as taken.")

    @Parameter(title: "Medication")
    var medication: SpokenMedication

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$medication)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await MarkDoseTakenIntent(medication: medication.base, scheduledDate: nil).perform()
    }
}
