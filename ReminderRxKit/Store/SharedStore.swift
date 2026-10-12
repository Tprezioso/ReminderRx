//
//  SharedStore.swift
//  ReminderRxKit
//

import Foundation
import SwiftData

/// The SwiftData store, kept in the App Group so the app, widgets and intents share it.
public enum SharedStore {
    public static let appGroupID = "group.com.Swifttom.ReminderRx"
    /// 2.1 added `Person`, `SymptomEntry` and two optional `Medication` properties. These are
    /// additive changes, so SwiftData migrates 2.0 stores automatically.
    public static let schema = Schema([Medication.self, DoseLog.self, Person.self, SymptomEntry.self])

    public static let container: ModelContainer = {
        do {
            return try makeContainer()
        } catch {
            fatalError("Failed to open the ReminderRx store: \(error)")
        }
    }()

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            : ModelConfiguration(schema: schema, groupContainer: .identifier(appGroupID))
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// Settings shared with the widget extension.
    public static var defaults: UserDefaults { UserDefaults(suiteName: appGroupID) ?? .standard }
}
