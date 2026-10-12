//
//  HealthMetricsService.swift
//  ReminderRx
//

import Foundation
import HealthKit
import ReminderRxKit

/// Daily values for a Health metric. A protocol so Debug builds can chart sample data.
protocol HealthMetricsProviding: Sendable {
    func requestAccess(to metric: HealthMetric) async throws
    func points(for metric: HealthMetric, from start: Date, to end: Date, usesMetric: Bool) async throws -> [MetricPoint]
}

/// Reads vitals from the Health app. Read-only: Script Tracker never writes to Health.
/// HealthKit doesn't reveal whether read access was denied, so "no data" covers both cases.
final class HealthMetricsService: HealthMetricsProviding {
    private let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess(to metric: HealthMetric) async throws {
        try await store.requestAuthorization(toShare: [], read: Self.types(for: metric))
    }

    func points(for metric: HealthMetric, from start: Date, to end: Date, usesMetric: Bool) async throws -> [MetricPoint] {
        switch metric {
        case .bloodPressure:
            let systolic = try await dailyAverages(.bloodPressureSystolic, unit: .millimeterOfMercury(), from: start, to: end)
            let diastolic = try await dailyAverages(.bloodPressureDiastolic, unit: .millimeterOfMercury(), from: start, to: end)
            return systolic.keys.sorted().map { day in
                MetricPoint(day: day, value: systolic[day]!, secondary: diastolic[day])
            }
        case .bloodGlucose:
            let unit = usesMetric
                ? HKUnit.moleUnit(with: .milli, molarMass: HKUnitMolarMassBloodGlucose).unitDivided(by: .liter())
                : HKUnit(from: "mg/dL")
            return try await points(.bloodGlucose, unit: unit, from: start, to: end)
        case .restingHeartRate:
            return try await points(.restingHeartRate, unit: .count().unitDivided(by: .minute()), from: start, to: end)
        case .bodyMass:
            return try await points(.bodyMass, unit: usesMetric ? .gramUnit(with: .kilo) : .pound(), from: start, to: end)
        case .sleep:
            return try await sleepHours(from: start, to: end)
        }
    }

    private static func types(for metric: HealthMetric) -> Set<HKObjectType> {
        switch metric {
        case .bloodPressure: [HKQuantityType(.bloodPressureSystolic), HKQuantityType(.bloodPressureDiastolic)]
        case .bloodGlucose: [HKQuantityType(.bloodGlucose)]
        case .restingHeartRate: [HKQuantityType(.restingHeartRate)]
        case .bodyMass: [HKQuantityType(.bodyMass)]
        case .sleep: [HKCategoryType(.sleepAnalysis)]
        }
    }

    private func points(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async throws -> [MetricPoint] {
        try await dailyAverages(identifier, unit: unit, from: start, to: end)
            .sorted { $0.key < $1.key }
            .map { MetricPoint(day: $0.key, value: $0.value) }
    }

    private func dailyAverages(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async throws -> [Date: Double] {
        let calendar = Calendar.current
        let anchor = calendar.startOfDay(for: start)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: anchor, end: end)),
            options: .discreteAverage,
            anchorDate: anchor,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        var values: [Date: Double] = [:]
        collection.enumerateStatistics(from: anchor, to: end) { statistics, _ in
            if let quantity = statistics.averageQuantity() {
                values[calendar.startOfDay(for: statistics.startDate)] = quantity.doubleValue(for: unit)
            }
        }
        return values
    }

    /// Hours asleep per night, credited to the day the person woke up.
    private func sleepHours(from start: Date, to end: Date) async throws -> [MetricPoint] {
        let calendar = Calendar.current
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: [SortDescriptor(\.endDate)]
        )
        let samples = try await descriptor.result(for: store)
        var hours: [Date: Double] = [:]
        for sample in samples where asleep.contains(sample.value) {
            hours[calendar.startOfDay(for: sample.endDate), default: 0] += sample.endDate.timeIntervalSince(sample.startDate) / 3600
        }
        return hours.sorted { $0.key < $1.key }.map { MetricPoint(day: $0.key, value: $0.value) }
    }
}

#if DEBUG
/// Plausible readings that improve after `pivot`, for screenshots and the simulator (`-mockHealth`).
struct SampleHealthMetrics: HealthMetricsProviding {
    let pivot: Date

    func requestAccess(to metric: HealthMetric) async throws {}

    func points(for metric: HealthMetric, from start: Date, to end: Date, usesMetric: Bool) async throws -> [MetricPoint] {
        let calendar = Calendar.current
        var generator = SplitMix(seed: metric.rawValue.unicodeScalars.reduce(0) { $0 &+ UInt64($1.value) })
        var points: [MetricPoint] = []
        var day = calendar.startOfDay(for: start)
        while day <= end {
            // Not every day has a reading, like real home measurements.
            if Double.random(in: 0..<1, using: &generator) < 0.8 {
                let after = day >= calendar.startOfDay(for: pivot)
                let days = Double(calendar.dateComponents([.day], from: pivot, to: day).day ?? 0)
                let settle = after ? min(days / 21, 1) : 0
                let noise = { (spread: Double) in Double.random(in: -spread...spread, using: &generator) }
                switch metric {
                case .bloodPressure:
                    points.append(MetricPoint(day: day, value: 143 - 14 * settle + noise(4), secondary: 92 - 9 * settle + noise(3)))
                case .bloodGlucose:
                    let mgdl = 132 - 22 * settle + noise(8)
                    points.append(MetricPoint(day: day, value: usesMetric ? mgdl / 18 : mgdl))
                case .restingHeartRate:
                    points.append(MetricPoint(day: day, value: 74 - 6 * settle + noise(3)))
                case .bodyMass:
                    let pounds = 192 - 4 * settle + noise(1)
                    points.append(MetricPoint(day: day, value: usesMetric ? pounds / 2.2046 : pounds))
                case .sleep:
                    points.append(MetricPoint(day: day, value: 6.4 + 0.6 * settle + noise(0.7)))
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return points
    }
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
#endif
