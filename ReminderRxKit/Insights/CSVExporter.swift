//
//  CSVExporter.swift
//  ReminderRxKit
//

import Foundation

/// Every dose as a spreadsheet: one row per dose, RFC 4180 quoting, 24-hour local times.
public enum CSVExporter {
    public static let header = ["Date", "Scheduled", "Medication", "Strength", "Person", "Amount", "Status", "Logged At"]

    public static func csv(_ records: [DoseRecord], calendar: Calendar = .current) -> String {
        let day = formatter("yyyy-MM-dd", calendar)
        let time = formatter("HH:mm", calendar)
        let stamp = formatter("yyyy-MM-dd HH:mm", calendar)

        let rows: [[String]] = records.map { record in
            let scheduled: String = record.scheduledDate.map { time.string(from: $0) } ?? ""
            let logged: String = record.loggedAt.map { stamp.string(from: $0) } ?? ""
            let amount = "\(record.quantity) \(record.unit)"
            return [day.string(from: record.date), scheduled, record.medicationName, record.dosage,
                    record.personName, amount, record.status.rawValue, logged]
        }
        return ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes a field when it contains a comma, quote or line break, doubling inner quotes.
    public static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}
