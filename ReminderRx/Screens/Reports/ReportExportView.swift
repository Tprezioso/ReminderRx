//
//  ReportExportView.swift
//  ReminderRx
//

import PDFKit
import ReminderRxKit
import SwiftData
import SwiftUI

/// Creates a PDF report for a doctor visit, or a CSV of every dose, and shares it.
struct ReportExportView: View {
    enum Format: String, CaseIterable, Identifiable {
        case pdf = "PDF Report", csv = "Spreadsheet (CSV)"
        var id: Self { self }
    }

    enum Period: Int, CaseIterable, Identifiable {
        case month = 30, quarter = 90, year = 365
        var id: Self { self }
        var title: String {
            switch self {
            case .month: "30 Days"
            case .quarter: "90 Days"
            case .year: "1 Year"
            }
        }
    }

    /// The medications to include (already filtered by person, if any).
    let medications: [Medication]
    /// Journal entries for the same person; those in the period get their own pages.
    let journal: [SymptomEntry]
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var format: Format = .pdf
    @State private var period: Period = .month
    @State private var file: URL?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Format", selection: $format) {
                        ForEach(Format.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    Text(format == .pdf
                         ? "A summary of adherence, each medication, and missed or skipped doses — ready to show your doctor."
                         : "Every scheduled and as-needed dose, one per row. Opens in Numbers, Excel or Google Sheets.")
                }

                if let file {
                    Section {
                        if format == .pdf {
                            PDFPreview(url: file)
                                .frame(height: 420)
                                .listRowInsets(EdgeInsets())
                        }
                        ShareLink(item: file) {
                            Label("Share \(format == .pdf ? "Report" : "Spreadsheet")", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .task(id: "\(format.rawValue)-\(period.rawValue)") { create() }
        }
    }

    private func create() {
        file = nil
        errorMessage = nil
        let summary = ReportBuilder.summary(
            title: title,
            medications: medications.map { $0.reportValue() },
            days: period.rawValue,
            now: .now
        )
        do {
            switch format {
            case .pdf:
                let entries = journal.filter { $0.day >= summary.start }
                file = try ReportPDFRenderer.render(
                    summary,
                    extraPages: JournalReportPages.pages(entries: entries, start: summary.start, end: summary.end)
                )
            case .csv:
                let url = URL.temporaryDirectory.appending(path: ReportPDFRenderer.fileName(for: summary, extension: "csv"))
                try CSVExporter.csv(summary.records).write(to: url, atomically: true, encoding: .utf8)
                file = url
            }
        } catch {
            errorMessage = "Couldn't create the file: \(error.localizedDescription)"
        }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .secondarySystemBackground
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
