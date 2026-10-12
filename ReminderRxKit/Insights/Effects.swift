//
//  Effects.swift
//  ReminderRxKit
//

import Foundation

/// Health app measurements that can be charted against medications.
public enum HealthMetric: String, CaseIterable, Identifiable, Sendable {
    case bloodPressure, bloodGlucose, restingHeartRate, bodyMass, sleep

    public var id: Self { self }

    public var title: String {
        switch self {
        case .bloodPressure: "Blood Pressure"
        case .bloodGlucose: "Blood Glucose"
        case .restingHeartRate: "Resting Heart Rate"
        case .bodyMass: "Weight"
        case .sleep: "Sleep"
        }
    }

    public var symbolName: String {
        switch self {
        case .bloodPressure: "heart.text.square.fill"
        case .bloodGlucose: "drop.fill"
        case .restingHeartRate: "heart.fill"
        case .bodyMass: "scalemass.fill"
        case .sleep: "bed.double.fill"
        }
    }

    /// The unit shown next to values. Glucose and weight follow the person's measurement system.
    public func unit(usesMetric: Bool) -> String {
        switch self {
        case .bloodPressure: "mmHg"
        case .bloodGlucose: usesMetric ? "mmol/L" : "mg/dL"
        case .restingHeartRate: "bpm"
        case .bodyMass: usesMetric ? "kg" : "lb"
        case .sleep: "hr"
        }
    }

    public func format(_ value: Double, secondary: Double? = nil, usesMetric: Bool) -> String {
        let digits = (self == .bloodGlucose && usesMetric) || self == .bodyMass || self == .sleep ? 1 : 0
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(digits))
        if let secondary { return "\(value.formatted(style))/\(secondary.formatted(style))" }
        return value.formatted(style)
    }
}

/// One day's value for a metric: the daily average, or total hours for sleep. Blood pressure
/// keeps diastolic in `secondary`.
public struct MetricPoint: Identifiable, Hashable, Sendable {
    public var day: Date
    public var value: Double
    public var secondary: Double?
    public var id: Date { day }

    public init(day: Date, value: Double, secondary: Double? = nil) {
        self.day = day
        self.value = value
        self.secondary = secondary
    }
}

/// Averages in the windows before and after a medication started.
public struct BeforeAfter: Hashable, Sendable {
    public var before: Double
    public var beforeSecondary: Double?
    public var after: Double
    public var afterSecondary: Double?
    public var beforeCount: Int
    public var afterCount: Int
    public var windowDays: Int

    public var change: Double { after - before }
}

public enum EffectsAnalysis {
    /// Compares the `windowDays` before `pivot` with the `windowDays` from `pivot` on.
    /// Returns `nil` unless each side has at least `minimumPoints` readings.
    public static func beforeAfter(
        _ points: [MetricPoint],
        pivot: Date,
        windowDays: Int = 30,
        minimumPoints: Int = 3,
        calendar: Calendar = .current
    ) -> BeforeAfter? {
        let pivotDay = calendar.startOfDay(for: pivot)
        guard let windowStart = calendar.date(byAdding: .day, value: -windowDays, to: pivotDay),
              let windowEnd = calendar.date(byAdding: .day, value: windowDays, to: pivotDay) else { return nil }
        let before = points.filter { $0.day >= windowStart && $0.day < pivotDay }
        let after = points.filter { $0.day >= pivotDay && $0.day < windowEnd }
        guard before.count >= minimumPoints, after.count >= minimumPoints else { return nil }
        return BeforeAfter(
            before: average(before.map(\.value)),
            beforeSecondary: averageOptional(before.compactMap(\.secondary)),
            after: average(after.map(\.value)),
            afterSecondary: averageOptional(after.compactMap(\.secondary)),
            beforeCount: before.count,
            afterCount: after.count,
            windowDays: windowDays
        )
    }

    private static func average(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(max(values.count, 1))
    }

    private static func averageOptional(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : average(values)
    }
}
