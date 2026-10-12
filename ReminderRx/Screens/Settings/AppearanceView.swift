//
//  AppearanceView.swift
//  ReminderRx
//

import ReminderRxKit
import SwiftUI

/// Settings › Icon & Theme (Plus): alternate app icons and color themes.
struct AppearanceView: View {
    /// `nil` is the primary icon; others match `AppIcon-<name>` sets in the asset catalog.
    static let icons: [String?] = [nil, "Purple", "Pink", "Mint", "Sunset", "Midnight", "Graphite"]

    @Environment(PurchaseManager.self) private var purchases
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue
    @State private var currentIcon = UIApplication.shared.alternateIconName.map { $0.replacingOccurrences(of: "AppIcon-", with: "") }
    @State private var paywall: PlusFeature?
    @State private var errorMessage: String?

    private var theme: AppTheme { AppTheme.current(themeRaw, isPlus: purchases.isPlus) }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 16)], spacing: 16) {
                    ForEach(Self.icons, id: \.self) { icon in
                        Button {
                            purchases.unlock(.appearance, paywall: $paywall) { setIcon(icon) }
                        } label: {
                            VStack(spacing: 6) {
                                Image("IconPreview-\(icon ?? "Default")")
                                    .resizable()
                                    .frame(width: 64, height: 64)
                                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(icon == currentIcon ? Color.accentColor : .clear, lineWidth: 3)
                                    }
                                Text(icon ?? "Blue").font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(icon == currentIcon ? .isSelected : [])
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("App Icon")
            }

            Section("Theme") {
                ForEach(AppTheme.allCases) { option in
                    Button {
                        purchases.unlock(.appearance, paywall: $paywall) { themeRaw = option.rawValue }
                    } label: {
                        HStack {
                            LinearGradient(colors: option.wash, startPoint: .topLeading, endPoint: .bottomTrailing)
                                .frame(width: 28, height: 28)
                                .clipShape(.circle)
                            Text(option.title).foregroundStyle(.primary)
                            Spacer()
                            if option == theme {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }

            if !purchases.isPlus {
                Section {
                    Button("Unlock Icons & Themes with Plus", systemImage: "sparkles") { paywall = .appearance }
                }
            }
        }
        .navigationTitle("Icon & Theme")
        .plusPaywall($paywall)
    }

    private func setIcon(_ icon: String?) {
        guard icon != currentIcon else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(icon.map { "AppIcon-\($0)" })
                currentIcon = icon
            } catch {
                errorMessage = "Couldn't change the icon: \(error.localizedDescription)"
            }
        }
    }
}
