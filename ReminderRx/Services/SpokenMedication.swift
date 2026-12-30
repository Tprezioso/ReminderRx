//
//  SpokenMedication.swift
//  ReminderRx
//

import AppIntents
import ReminderRxKit

/// The medication slot in Siri phrases. Xcode only trains Siri on entities declared in the app
/// target; using `MedicationEntity` from ReminderRxKit makes training fail for every phrase.
struct SpokenMedication: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Medication"
    static let defaultQuery = SpokenMedicationQuery()

    let base: MedicationEntity

    var id: UUID { base.id }
    var displayRepresentation: DisplayRepresentation { base.displayRepresentation }
}
