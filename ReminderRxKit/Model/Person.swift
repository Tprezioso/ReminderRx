//
//  Person.swift
//  ReminderRxKit
//

import Foundation
import SwiftData

/// Someone else whose medications are tracked on this device (a parent, a child, a pet).
/// Medications with no person belong to the device owner, shown as "Me".
@Model
public final class Person {
    public var id: UUID = UUID()
    public var name: String = ""
    var colorRaw: String = MedColor.teal.rawValue
    public var symbolName: String = "person.fill"
    public var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Medication.person)
    public var medications: [Medication]? = []

    @Relationship(deleteRule: .nullify, inverse: \SymptomEntry.person)
    public var symptomEntries: [SymptomEntry]? = []

    public init(id: UUID = UUID(), name: String, color: MedColor = .teal, symbolName: String = "person.fill", createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.colorRaw = color.rawValue
        self.symbolName = symbolName
        self.createdAt = createdAt
    }

    public var color: MedColor {
        get { MedColor(rawValue: colorRaw) ?? .teal }
        set { colorRaw = newValue.rawValue }
    }
}
