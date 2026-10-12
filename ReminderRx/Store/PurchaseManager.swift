//
//  PurchaseManager.swift
//  ReminderRx
//

import OSLog
import ReminderRxKit
import StoreKit
import WidgetKit

/// Tracks whether Script Tracker Plus is active and which lifetime product this person sees.
@MainActor
@Observable
final class PurchaseManager {
    static let shared = PurchaseManager()

    /// Starts from the cached value so gated UI doesn't flash locked before StoreKit answers.
    private(set) var isPlus = PlusStatus.isActive
    private(set) var activeProductID: String?
    /// People who first downloaded 1.x see the Founder lifetime price.
    private(set) var isFounderEligible = false

    private let logger = Logger(subsystem: "com.Swifttom.ReminderRx", category: "Purchases")
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    var lifetimeProductID: String {
        isFounderEligible ? PlusProducts.founderLifetime : PlusProducts.lifetime
    }

    var isLifetime: Bool {
        activeProductID == PlusProducts.lifetime || activeProductID == PlusProducts.founderLifetime
    }

    /// Call once at launch: refreshes entitlements and listens for purchases made elsewhere
    /// (another device, Family Sharing, Ask to Buy approvals, refunds).
    func start() async {
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result {
                        await transaction.finish()
                    }
                    await self?.refresh()
                }
            }
        }
        await refresh()
        await checkFounderEligibility()
    }

    func refresh() async {
        var active: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  PlusProducts.all.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            if let expiration = transaction.expirationDate, expiration < .now { continue }
            active = transaction.productID
            // A lifetime unlock outranks any subscription for display.
            if transaction.productType == .nonConsumable { break }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-plusUnlocked") { active = active ?? PlusProducts.lifetime }
        #endif

        activeProductID = active
        let isActive = active != nil
        if isActive != PlusStatus.isActive {
            PlusStatus.isActive = isActive
            WidgetCenter.shared.reloadAllTimelines()
        }
        isPlus = isActive
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            logger.error("Restore failed: \(error)")
        }
        await refresh()
    }

    private func checkFounderEligibility() async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-forceFounder") {
            isFounderEligible = true
            return
        }
        #endif
        guard let result = try? await AppTransaction.shared, case .verified(let appTransaction) = result else { return }
        isFounderEligible = FounderEligibility.isEligible(
            originalAppVersion: appTransaction.originalAppVersion,
            isProduction: appTransaction.environment == .production
        )
    }
}
