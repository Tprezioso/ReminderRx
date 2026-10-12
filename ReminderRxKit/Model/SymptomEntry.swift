//
//  SymptomEntry.swift
//  ReminderRxKit
//

import Foundation
import SwiftData

/// One journal entry: how someone felt on a given day, with optional symptom tags and a note.
@Model
public final class SymptomEntry {
    public var id: UUID = UUID()
    /// Start of the day the entry describes. One entry per person per day.
    public var day: Date = Date()
    public var loggedAt: Date = Date()
    /// 1 (awful) … 5 (great).
    public var mood: Int = 3
    /// 0 (none) … 3 (severe), for the symptoms tagged.
    public var severity: Int = 0
    // Stored as JSON, like `Medication.scheduleData`, so the store stays CloudKit-compatible.
    var tagsData: Data = Data()
    public var note: String = ""
    public var person: Person?

    public init(day: Date, mood: Int, severity: Int = 0, tags: [String] = [], note: String = "", loggedAt: Date = .now, calendar: Calendar = .current) {
        self.day = calendar.startOfDay(for: day)
        self.mood = mood
        self.severity = severity
        self.tagsData = (try? JSONEncoder().encode(tags)) ?? Data()
        self.note = note
        self.loggedAt = loggedAt
    }

    public var tags: [String] {
        get { (try? JSONDecoder().decode([String].self, from: tagsData)) ?? [] }
        set { tagsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}
