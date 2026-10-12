//
//  Plus.swift
//  ReminderRxKit
//

import Foundation

/// Product identifiers for Script Tracker Plus. They must match App Store Connect and
/// `Products.storekit`, and can never be reused once created there.
public enum PlusProducts {
    public static let monthly = "com.Swifttom.ReminderRx.plus.monthly"
    public static let yearly = "com.Swifttom.ReminderRx.plus.yearly"
    public static let lifetime = "com.Swifttom.ReminderRx.plus.lifetime"
    /// The same unlock as `lifetime`, at a lower price, offered only to people who used 1.x.
    public static let founderLifetime = "com.Swifttom.ReminderRx.plus.lifetime.founder"

    public static let subscriptions = [yearly, monthly]
    public static let all: Set<String> = [monthly, yearly, lifetime, founderLifetime]
}

/// Whether Plus is active, mirrored into the App Group so widgets and intents can read it.
public enum PlusStatus {
    static let key = "isPlusActive"

    public static var isActive: Bool {
        get { SharedStore.defaults.bool(forKey: key) }
        set { SharedStore.defaults.set(newValue, forKey: key) }
    }
}

/// Who gets the Founder price: anyone whose first download of the app was a 1.x build.
public enum FounderEligibility {
    /// 1.x shipped as builds 1–3. Build 4 was a rejected 2.0 upload; 2.0 shipped as build 5+.
    public static let firstBuildAfter1x = 4

    /// `originalAppVersion` is the `CFBundleVersion` (build number) of the first download.
    /// Sandbox and TestFlight always report "1.0", so only production receipts count.
    public static func isEligible(originalAppVersion: String, isProduction: Bool) -> Bool {
        guard isProduction,
              let build = Int(originalAppVersion.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return false }
        return build < firstBuildAfter1x
    }
}

/// What Plus unlocks, in the order the paywall lists it.
public enum PlusFeature: String, CaseIterable, Identifiable, Sendable {
    case effects, reports, people, insights, journal, appearance

    public var id: Self { self }

    public var title: String {
        switch self {
        case .effects: "Medication Effects"
        case .reports: "Doctor Reports"
        case .people: "Family & Caregiving"
        case .insights: "Insights & Full History"
        case .journal: "Symptom Journal"
        case .appearance: "Icons & Themes"
        }
    }

    public var subtitle: String {
        switch self {
        case .effects: "See your blood pressure, glucose, heart rate, weight or sleep from Health next to when each medication started."
        case .reports: "Share a PDF summary with your doctor, or export every dose as a spreadsheet."
        case .people: "Track medications for a parent, a child, or a pet, with reminders labeled for each person."
        case .insights: "90-day and 1-year history, your most-missed medications, and the times of day you slip."
        case .journal: "Log how you feel and any side effects, and spot patterns alongside your doses."
        case .appearance: "Alternate app icons and color themes."
        }
    }

    public var symbolName: String {
        switch self {
        case .effects: "waveform.path.ecg"
        case .reports: "doc.richtext"
        case .people: "person.2.fill"
        case .insights: "chart.line.uptrend.xyaxis"
        case .journal: "book.closed.fill"
        case .appearance: "paintpalette.fill"
        }
    }
}
