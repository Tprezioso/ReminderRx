//
//  PlusTests.swift
//  ReminderRxTests
//

import ReminderRxKit
import Testing

@Suite struct FounderEligibilityTests {
    @Test(arguments: ["1", "2", "3", " 3 "])
    func oneXBuildsAreEligible(build: String) {
        #expect(FounderEligibility.isEligible(originalAppVersion: build, isProduction: true))
    }

    @Test(arguments: ["4", "5", "7", "12"])
    func twoOhAndLaterAreNot(build: String) {
        #expect(!FounderEligibility.isEligible(originalAppVersion: build, isProduction: true))
    }

    /// Marketing versions would make the check meaningless, so they never qualify.
    @Test(arguments: ["1.0", "2.0", ""])
    func nonBuildNumbersAreNot(version: String) {
        #expect(!FounderEligibility.isEligible(originalAppVersion: version, isProduction: true))
    }

    /// Sandbox and TestFlight always report "1.0"; even a 1.x-looking build only counts in production.
    @Test func onlyProductionCounts() {
        #expect(!FounderEligibility.isEligible(originalAppVersion: "3", isProduction: false))
    }

    @Test func productIDsAreDistinct() {
        #expect(PlusProducts.all.count == 4)
        #expect(Set(PlusProducts.subscriptions).isSubset(of: PlusProducts.all))
    }
}
