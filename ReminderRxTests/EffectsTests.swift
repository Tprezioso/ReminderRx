//
//  EffectsTests.swift
//  ReminderRxTests
//

import Foundation
import ReminderRxKit
import Testing

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

private let pivot = calendar.date(from: DateComponents(year: 2026, month: 5, day: 1))!

private func point(_ offset: Int, _ systolic: Double, _ diastolic: Double) -> MetricPoint {
    MetricPoint(day: calendar.date(byAdding: .day, value: offset, to: pivot)!, value: systolic, secondary: diastolic)
}

@Suite struct EffectsAnalysisTests {
    @Test func averagesEachSideOfTheStartDate() throws {
        let points = [
            point(-40, 170, 100), // outside the 30-day window
            point(-20, 144, 92), point(-10, 140, 90), point(-1, 142, 91),
            point(0, 130, 84), point(5, 128, 82), point(20, 126, 80),
            point(45, 110, 70), // outside
        ]
        let result = try #require(EffectsAnalysis.beforeAfter(points, pivot: pivot, calendar: calendar))
        #expect(result.before == 142)
        #expect(result.beforeSecondary == 91)
        #expect(result.after == 128)
        #expect(result.afterSecondary == 82)
        #expect(result.beforeCount == 3)
        #expect(result.change == -14)
    }

    @Test func needsEnoughReadingsOnBothSides() {
        let points = [point(-3, 140, 90), point(-2, 141, 90), point(2, 130, 80), point(3, 129, 80), point(4, 128, 80)]
        #expect(EffectsAnalysis.beforeAfter(points, pivot: pivot, calendar: calendar) == nil)
    }

    @Test func formatsPerMetricAndMeasurementSystem() {
        #expect(HealthMetric.bloodPressure.format(128.4, secondary: 81.6, usesMetric: false) == "128/82")
        #expect(HealthMetric.bloodGlucose.format(101.2, usesMetric: false) == "101")
        #expect(HealthMetric.bloodGlucose.format(5.62, usesMetric: true) == "5.6")
        #expect(HealthMetric.bodyMass.unit(usesMetric: false) == "lb")
        #expect(HealthMetric.sleep.format(7.26, usesMetric: false) == "7.3")
    }
}
