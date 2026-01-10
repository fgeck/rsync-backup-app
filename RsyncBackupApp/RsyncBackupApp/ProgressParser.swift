import Foundation

struct BackupProgress {
    var bytesTransferred: Int64 = 0
    var percentage: Int = 0
    var speed: String = ""
    var eta: String = ""
}

final class ProgressParser {
    private static let progressRegex = try? NSRegularExpression(
        pattern: #"\s*([\d,]+)\s+(\d+)%\s+([\d.]+[KMG]?B/s)\s+(\d+:\d+:\d+)"#
    )
    private static let percentageRegex = try? NSRegularExpression(
        pattern: #"(\d+)%"#
    )

    private static let skipPrefixes = [
        "sending incremental file list",
        "sent ",
        "total size",
        "speedup is",
        "building file list",
        "delta-transmission",
        "receiving file list",
        "done",
        "./"
    ]

    func parseProgress(line: String) -> BackupProgress? {
        if let match = Self.progressRegex?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
            return extractFullProgress(from: line, match: match)
        }

        if let match = Self.percentageRegex?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
           let percentRange = Range(match.range(at: 1), in: line),
           let percentage = Int(line[percentRange]) {
            return BackupProgress(percentage: percentage)
        }

        return nil
    }

    func parseFileName(line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty,
              !Self.skipPrefixes.contains(where: { trimmed.lowercased().hasPrefix($0.lowercased()) }),
              !trimmed.contains("%"),
              !trimmed.contains("xfer#"),
              !trimmed.contains("to-check=") else {
            return nil
        }

        return trimmed.components(separatedBy: "/").last
    }

    // MARK: - Private

    private func extractFullProgress(from line: String, match: NSTextCheckingResult) -> BackupProgress {
        var progress = BackupProgress()

        if let range = Range(match.range(at: 1), in: line) {
            let bytesStr = String(line[range]).replacingOccurrences(of: ",", with: "")
            progress.bytesTransferred = Int64(bytesStr) ?? 0
        }

        if let range = Range(match.range(at: 2), in: line) {
            progress.percentage = Int(line[range]) ?? 0
        }

        if let range = Range(match.range(at: 3), in: line) {
            progress.speed = String(line[range])
        }

        if let range = Range(match.range(at: 4), in: line) {
            progress.eta = String(line[range])
        }

        return progress
    }
}
