//
//  ReportPDFRenderer.swift
//  ReminderRx
//

import Charts
import ReminderRxKit
import SwiftUI

/// Lays a `ReportSummary` out as US Letter pages and writes them to a PDF file.
@MainActor
enum ReportPDFRenderer {
    static let pageSize = CGSize(width: 612, height: 792)

    /// Extra pages contributed by other features (journal), drawn after the summary.
    static func render(_ summary: ReportSummary, extraPages: [AnyView] = []) throws -> URL {
        try render(header: ReportHeader(summary), pages: pages(for: summary) + extraPages)
    }

    static func render(header: ReportHeader, pages: [AnyView]) throws -> URL {
        let url = URL.temporaryDirectory.appending(path: header.fileName(extension: "pdf"))
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for (index, page) in pages.enumerated() {
            let renderer = ImageRenderer(content:
                ReportPage(header: header, number: index + 1, count: pages.count) { page }
                    .environment(\.colorScheme, .light)
            )
            renderer.proposedSize = ProposedViewSize(pageSize)
            renderer.render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return url
    }

    static func fileName(for summary: ReportSummary, extension ext: String) -> String {
        ReportHeader(summary).fileName(extension: ext)
    }

    private static let firstPageRows = 6
    private static let medicationRowsPerPage = 16
    private static let exceptionRowsPerPage = 30

    private static func pages(for summary: ReportSummary) -> [AnyView] {
        var pages: [AnyView] = []
        let rows = summary.rows
        pages.append(AnyView(
            VStack(alignment: .leading, spacing: 18) {
                SummaryTiles(summary: summary)
                ReportSection("Daily Adherence") { ReportAdherenceChart(days: summary.days, start: summary.start, end: summary.end) }
                ReportSection("Medications") { MedicationTable(rows: Array(rows.prefix(firstPageRows))) }
            }
        ))
        for chunk in rows.dropFirst(firstPageRows).chunked(medicationRowsPerPage) {
            pages.append(AnyView(ReportSection("Medications (continued)") { MedicationTable(rows: chunk) }))
        }
        let exceptions = summary.exceptions
        if exceptions.isEmpty {
            pages[0] = AnyView(VStack(alignment: .leading, spacing: 18) {
                pages[0]
                Text("No missed or skipped doses in this period.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            })
        } else {
            for (index, chunk) in exceptions.chunked(exceptionRowsPerPage).enumerated() {
                pages.append(AnyView(
                    ReportSection(index == 0 ? "Missed & Skipped Doses" : "Missed & Skipped Doses (continued)") {
                        ExceptionTable(records: chunk)
                    }
                ))
            }
        }
        return pages
    }
}

private extension Collection {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { offset in
            let start = index(startIndex, offsetBy: offset)
            let end = index(start, offsetBy: Swift.min(size, distance(from: start, to: endIndex)))
            return Array(self[start..<end])
        }
    }
}

// MARK: - Page chrome

/// What a report page's header shows.
struct ReportHeader {
    var heading = "Medication Report"
    var title: String
    var start: Date
    var end: Date
    var generatedAt = Date.now

    init(heading: String = "Medication Report", title: String, start: Date, end: Date, generatedAt: Date = .now) {
        self.heading = heading
        self.title = title
        self.start = start
        self.end = end
        self.generatedAt = generatedAt
    }

    init(_ summary: ReportSummary) {
        self.init(title: summary.title, start: summary.start, end: summary.end, generatedAt: summary.generatedAt)
    }

    func fileName(extension ext: String) -> String {
        let date = generatedAt.formatted(.iso8601.year().month().day())
        let name = "\(heading) \(title)".replacingOccurrences(of: "/", with: "-")
        return "\(name) \(date).\(ext)"
    }
}

private struct ReportPage<Content: View>: View {
    let header: ReportHeader
    let number: Int
    let count: Int
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(header.heading).font(.system(size: 20, weight: .bold))
                    Text(header.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(header.start.formatted(date: .abbreviated, time: .omitted)) – \(header.end.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Generated \(header.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 10)
            Rectangle().fill(Color.purple.gradient).frame(height: 2).padding(.bottom, 16)

            content
            Spacer(minLength: 0)

            HStack {
                Text("Script Tracker · For discussion with your care team. Not medical advice.")
                Spacer()
                Text("Page \(number) of \(count)")
            }
            .font(.system(size: 8))
            .foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(width: ReportPDFRenderer.pageSize.width, height: ReportPDFRenderer.pageSize.height, alignment: .topLeading)
        .background(.white)
        .fontDesign(.rounded)
    }
}

struct ReportSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            content
        }
    }
}

// MARK: - Content

private struct SummaryTiles: View {
    let summary: ReportSummary

    var body: some View {
        let missed = summary.rows.reduce(0) { $0 + $1.missed }
        let skipped = summary.rows.reduce(0) { $0 + $1.skipped }
        HStack(spacing: 10) {
            tile("Doses taken", summary.overallRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
            tile("Missed", "\(missed)")
            tile("Skipped", "\(skipped)")
            tile("Current streak", "\(summary.currentStreak) days")
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 18, weight: .bold))
            Text(title).font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(white: 0.95), in: .rect(cornerRadius: 8))
    }
}

/// Daily bars for a month; weekly bars for longer periods so the chart stays readable on paper.
struct ReportAdherenceChart: View {
    let days: [DayAdherence]
    let start: Date
    let end: Date

    private struct Bucket: Identifiable {
        var start: Date
        var rate: Double
        var id: Date { start }
    }

    private var buckets: [Bucket] {
        let calendar = Calendar.current
        guard days.count > 35 else {
            return days.compactMap { day in day.rate.map { Bucket(start: day.day, rate: $0) } }
        }
        let weeks = Dictionary(grouping: days) { calendar.dateInterval(of: .weekOfYear, for: $0.day)?.start ?? $0.day }
        return weeks.compactMap { start, days in
            let scheduled = days.reduce(0) { $0 + $1.scheduled }
            let taken = days.reduce(0) { $0 + $1.taken }
            return scheduled == 0 ? nil : Bucket(start: start, rate: Double(taken) / Double(scheduled))
        }
        .sorted { $0.start < $1.start }
    }

    var body: some View {
        let isWeekly = days.count > 35
        Chart(buckets) { bucket in
            BarMark(
                x: .value("Date", bucket.start, unit: isWeekly ? .weekOfYear : .day),
                y: .value("Taken", bucket.rate * 100)
            )
            .foregroundStyle(Theme.adherenceColor(bucket.rate))
            .cornerRadius(2)
        }
        .chartYScale(domain: 0...100)
        .chartXScale(domain: Calendar.current.startOfDay(for: start)...end)
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%").font(.system(size: 8)) }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.system(size: 8))
            }
        }
        .frame(height: 150)
    }
}

private struct MedicationTable: View {
    let rows: [MedicationReportRow]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                header("Medication"); header("Schedule"); header("Started"); header("Taken"); header("Missed"); header("Supply")
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(rows) { row in
                let medication = row.medication
                GridRow(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(medication.name).font(.system(size: 10, weight: .semibold))
                        Text([medication.dosage, medication.form.displayName].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 8)).foregroundStyle(.secondary)
                        if medication.archivedAt != nil {
                            Text("Stopped").font(.system(size: 8)).foregroundStyle(.orange)
                        }
                    }
                    cell(medication.schedule.summary)
                    cell(medication.startedAt.formatted(date: .abbreviated, time: .omitted))
                    cell(row.rate.map { "\($0.formatted(.percent.precision(.fractionLength(0)))) (\(row.taken)/\(row.scheduled))" }
                         ?? (row.asNeeded > 0 ? "\(row.asNeeded) as needed" : "—"))
                    cell("\(row.missed)")
                    cell(supply(medication))
                }
            }
        }
    }

    private func supply(_ medication: ReportMedication) -> String {
        guard medication.tracksSupply else { return "—" }
        let unit = medication.form.unitName(for: medication.pillsRemaining)
        if let days = medication.daysOfSupplyLeft { return "\(medication.pillsRemaining) \(unit) (~\(days)d)" }
        return "\(medication.pillsRemaining) \(unit)"
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func cell(_ text: String) -> some View {
        Text(text).font(.system(size: 9)).fixedSize(horizontal: false, vertical: true)
    }
}

private struct ExceptionTable: View {
    let records: [DoseRecord]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
            GridRow {
                header("Date"); header("Time"); header("Medication"); header("Person"); header("Status")
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(Array(records.enumerated()), id: \.offset) { _, record in
                GridRow {
                    cell(record.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    cell(record.scheduledDate?.formatted(date: .omitted, time: .shortened) ?? "")
                    cell([record.medicationName, record.dosage].filter { !$0.isEmpty }.joined(separator: " "))
                    cell(record.personName)
                    Text(record.status.rawValue)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(record.status == .missed ? .red : .orange)
                }
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func cell(_ text: String) -> some View {
        Text(text).font(.system(size: 9))
    }
}
