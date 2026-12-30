//
//  Theme.swift
//  ReminderRx
//

import ReminderRxKit
import SwiftUI

enum Theme {
    static let cornerRadius: CGFloat = 24
    static let spacing: CGFloat = 16

    /// The playful brand gradient used for hero elements like the daily ring.
    static let brandColors: [Color] = [.indigo, .purple, .pink]
    static let ringColors: [Color] = [.indigo, .purple, .pink, .orange]

    static func adherenceColor(_ rate: Double) -> Color {
        switch rate {
        case 0.8...: .green
        case 0.5..<0.8: .orange
        default: .red
        }
    }
}

/// Color themes (Plus). `classic` is the standard look and what everyone without Plus sees.
enum AppTheme: String, CaseIterable, Identifiable {
    case classic, ocean, sunset, forest, berry, graphite

    static let storageKey = "appTheme"

    var id: Self { self }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .ocean: "Ocean"
        case .sunset: "Sunset"
        case .forest: "Forest"
        case .berry: "Berry"
        case .graphite: "Graphite"
        }
    }

    var tint: Color {
        switch self {
        case .classic: .accentColor
        case .ocean: .teal
        case .sunset: .orange
        case .forest: .green
        case .berry: .pink
        case .graphite: .gray
        }
    }

    /// The two colors of the wash behind screens.
    var wash: [Color] {
        switch self {
        case .classic: [.accentColor, .purple]
        case .ocean: [.teal, .blue]
        case .sunset: [.orange, .pink]
        case .forest: [.green, .teal]
        case .berry: [.pink, .purple]
        case .graphite: [.gray, .gray]
        }
    }

    /// The saved theme, or `classic` without Plus.
    static func current(_ raw: String, isPlus: Bool) -> AppTheme {
        isPlus ? AppTheme(rawValue: raw) ?? .classic : .classic
    }
}

/// A soft theme-tinted wash behind grouped content.
struct BrandBackground: View {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue

    var body: some View {
        let wash = AppTheme.current(themeRaw, isPlus: PlusStatus.isActive).wash
        // An overlay, so the wash's height can't size the background: in a ZStack it left a gap
        // at the bottom of screens shorter than the wash, such as iPhones in landscape.
        Color(.systemGroupedBackground)
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [wash[0].opacity(0.22), wash[1].opacity(0.10), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 420)
            }
            .ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = Theme.spacing

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Theme.cornerRadius))
    }
}

extension View {
    func card(padding: CGFloat = Theme.spacing) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

/// A rounded, tinted label such as "Due now" or "Taken 8:04 AM".
struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: .capsule)
    }
}
