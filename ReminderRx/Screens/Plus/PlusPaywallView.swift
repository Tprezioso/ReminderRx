//
//  PlusPaywallView.swift
//  ReminderRx
//

import ReminderRxKit
import StoreKit
import SwiftUI

/// Explains Script Tracker Plus and sells it. Shown only when someone taps a Plus feature
/// or opens it from Settings — never from a reminder or while logging a dose.
struct PlusPaywallView: View {
    /// The feature that was tapped, listed first.
    var highlighted: PlusFeature?

    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @State private var isRestoring = false

    private var features: [PlusFeature] {
        guard let highlighted else { return PlusFeature.allCases }
        return [highlighted] + PlusFeature.allCases.filter { $0 != highlighted }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    header
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(features) { feature in
                            FeatureRow(feature: feature, isHighlighted: feature == highlighted)
                        }
                    }
                    .card(padding: 10)

                    products
                    footer
                }
                .padding()
            }
            .background(BrandBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .onInAppPurchaseCompletion { _, result in
            await purchases.refresh()
            guard case .success(.success(let verification)) = result else { return }
            // Handling completion here means StoreKit leaves finishing the transaction to us.
            if case .verified(let transaction) = verification {
                await transaction.finish()
            }
            if purchases.isPlus { dismiss() }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: Theme.brandColors, startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("Script Tracker Plus")
                .font(.largeTitle.bold())
            Text("Everything you use today stays free. Plus adds tools for doctor visits, family, and understanding how your medications work for you.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var products: some View {
        VStack(spacing: 12) {
            ForEach(PlusProducts.subscriptions, id: \.self) { id in
                ProductView(id: id) {
                    Image(systemName: id == PlusProducts.yearly ? "calendar.badge.checkmark" : "calendar")
                        .foregroundStyle(.tint)
                }
                .productViewStyle(.compact)
                .card()
            }
            ProductView(id: purchases.lifetimeProductID) {
                Image(systemName: "infinity").foregroundStyle(.tint)
            }
            .productViewStyle(.compact)
            .card()

            if purchases.isFounderEligible {
                Label("Founder price — thank you for using Script Tracker since 1.0.", systemImage: "heart.fill")
                    .font(.footnote)
                    .foregroundStyle(.pink)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Button {
                Task {
                    isRestoring = true
                    await purchases.restore()
                    isRestoring = false
                    if purchases.isPlus { dismiss() }
                }
            } label: {
                if isRestoring { ProgressView() } else { Text("Restore Purchases") }
            }
            .disabled(isRestoring)

            Text("Subscriptions renew automatically until canceled in Settings. The yearly plan starts with a one-week free trial for new subscribers, then renews at the yearly price shown above. Family Sharing included.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 20) {
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Link("Privacy Policy", destination: URL(string: "https://www.termsfeed.com/live/396af496-9914-4304-81ce-f6fc3acada1e")!)
            }
            .font(.caption)
        }
    }
}

private struct FeatureRow: View {
    let feature: PlusFeature
    let isHighlighted: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: feature.symbolName)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(LinearGradient(colors: Theme.brandColors, startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title).font(.headline)
                Text(feature.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(isHighlighted ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 16))
    }
}

/// Presents the paywall for a feature. Each screen keeps its own `@State var paywall: PlusFeature?`
/// so the sheet works from inside other sheets like Settings.
struct PlusPaywallModifier: ViewModifier {
    @Binding var feature: PlusFeature?

    func body(content: Content) -> some View {
        content.sheet(item: $feature) { feature in
            PlusPaywallView(highlighted: feature)
        }
    }
}

extension View {
    func plusPaywall(_ feature: Binding<PlusFeature?>) -> some View {
        modifier(PlusPaywallModifier(feature: feature))
    }
}

extension PurchaseManager {
    /// Runs `action` when Plus is active; otherwise asks for the paywall for `feature`.
    func unlock(_ feature: PlusFeature, paywall: Binding<PlusFeature?>, action: () -> Void) {
        if isPlus { action() } else { paywall.wrappedValue = feature }
    }
}

#Preview {
    PlusPaywallView(highlighted: .effects)
        .environment(PurchaseManager.shared)
}
