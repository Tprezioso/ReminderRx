//
//  InsightsSection.swift
//  ReminderRx
//

import ReminderRxKit
import SwiftUI

/// Plain-language insights for the selected History range, plus adherence by medication and
/// time of day. A Plus feature; free users see a blurred preview.
struct InsightsSection: View {
    let medications: [Medication]
    let days: Int
    let now: Date
    @Binding var paywall: PlusFeature?

    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        if purchases.isPlus {
            let report = makeReport()
            if !report.insights.isEmpty {
                Section("Insights") {
                    ForEach(report.insights) { InsightRow(insight: $0) }
                }
            }
            if report.byMedication.count > 1 {
                Section("By medication") {
                    ForEach(report.byMedication) { SliceRow(slice: $0) }
                }
            }
            if report.byTimeOfDay.count > 1 {
                Section("By time of day") {
                    ForEach(report.byTimeOfDay) { SliceRow(slice: $0) }
                }
            }
        } else {
            Section("Insights") {
                InsightRow(insight: Insight(
                    id: "teaser",
                    title: "Evening doses are hardest",
                    detail: "78% taken, compared with 97% for morning.",
                    symbolName: "clock.fill",
                    tone: .attention
                ))
                .blur(radius: 5)
                .overlay {
                    Button("Unlock Insights with Plus", systemImage: "sparkles") { paywall = .insights }
                        .buttonStyle(.glassProminent)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func makeReport() -> InsightsReport {
        let calendar = Calendar.current
        let values = medications.map { $0.reportValue() }
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now)) ?? now
        let previousStart = calendar.date(byAdding: .day, value: -days, to: start) ?? start
        let current = ReportBuilder.records(for: values, from: start, to: now, now: now)
        let previous = ReportBuilder.records(for: values, from: previousStart, to: start.addingTimeInterval(-1), now: now)
        return InsightsCalculator.report(current: current, previous: previous)
    }
}

private struct InsightRow: View {
    let insight: Insight

    private var tint: Color {
        switch insight.tone {
        case .positive: .green
        case .neutral: .blue
        case .attention: .orange
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: insight.symbolName)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.title).font(.headline)
                Text(insight.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SliceRow: View {
    let slice: AdherenceSlice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(slice.title)
                Spacer()
                Text(slice.rate.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            ProgressView(value: slice.rate)
                .tint(Theme.adherenceColor(slice.rate))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(slice.taken) of \(slice.scheduled) doses taken")
    }
}
