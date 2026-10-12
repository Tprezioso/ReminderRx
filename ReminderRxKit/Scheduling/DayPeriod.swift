//
//  DayPeriod.swift
//  ReminderRxKit
//

import Foundation

/// Groups the day's doses into sections on Today, and doses by time of day in insights.
public enum DayPeriod: CaseIterable, Identifiable {
    case morning, afternoon, evening, night

    public var id: Self { self }

    public init(_ date: Date, calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 5..<12: self = .morning
        case 12..<17: self = .afternoon
        case 17..<21: self = .evening
        default: self = .night
        }
    }

    public var title: String {
        switch self {
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .night: "Night"
        }
    }

    public var symbolName: String {
        switch self {
        case .morning: "sunrise.fill"
        case .afternoon: "sun.max.fill"
        case .evening: "sunset.fill"
        case .night: "moon.stars.fill"
        }
    }
}
