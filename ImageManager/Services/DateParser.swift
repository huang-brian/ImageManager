import Foundation

/// Extracts a date from an image filename using a cascading set of patterns.
/// **Priority 1 is always YYMMDD** (per spec). All other patterns follow.
struct DateParser {

    // MARK: - Month name table (abbreviated + full, case-insensitive)

    private static let monthNames: [String: Int] = [
        "jan": 1,  "january":   1,
        "feb": 2,  "february":  2,
        "mar": 3,  "march":     3,
        "apr": 4,  "april":     4,
        "may": 5,
        "jun": 6,  "june":      6,
        "jul": 7,  "july":      7,
        "aug": 8,  "august":    8,
        "sep": 9,  "sept":      9,  "september": 9,
        "oct": 10, "october":  10,
        "nov": 11, "november": 11,
        "dec": 12, "december": 12
    ]

    // MARK: - Public API

    /// Parse a date from a filename (including extension).
    /// Returns the first successful match in priority order, or nil.
    static func parse(filename: String) -> ParsedDate? {
        let stem = fileStem(filename)

        if let d = p1_YYMMDD(stem)            { return d }
        if let d = p2_YYYYMMDD(stem)          { return d }
        if let d = p3_YYYYsepMMsepDD("-", stem) { return d }
        if let d = p4_YYYYsepMMsepDD("_", stem) { return d }
        if let d = p5_YYYYsepMMsepDD(" ", stem) { return d }
        if let d = p6_YYYYMonthNameD(stem)    { return d }
        if let d = p7_DMonthNameYYYY(stem)    { return d }
        if let d = p8_MonthNameDYYYY(stem)    { return d }
        if let d = p9_YYYYMM(stem)            { return d }
        return p10_YYYYonly(stem)
    }

    /// Parse a date from a directory path (e.g., "2001/0111" for Nov 2001).
    /// Searches for YYYY/YYMM pattern where YYMM = year prefix + month.
    /// Returns the first successful match, or nil.
    static func parseDirectory(relativePath: String) -> ParsedDate? {
        let components = relativePath.split(separator: "/").map(String.init)

        for i in 0..<(components.count - 1) {
            let maybeYear = components[i]
            let maybeMonthFolder = components[i + 1]

            if let year = Int(maybeYear), maybeMonthFolder.count == 4,
               let folderCode = Int(maybeMonthFolder) {
                // Extract month from last 2 digits (first 2 are year prefix, meant to be ignored)
                let mm = folderCode % 100
                if validYear(year), validMonth(mm) {
                    return build(year: year, month: mm, day: 1,
                                 confidence: .medium, format: "YYYY/YYMM (directory, day=1)",
                                 isPartial: true)
                }
            }
        }
        return nil
    }

    // MARK: - Conflict detection

    /// Returns true (and the day gap) when the two date sources disagree by
    /// more than `thresholdDays`. Use 0 threshold to catch any mismatch.
    static func detectConflict(
        metadataDate: Date?,
        parsedDate: ParsedDate?,
        thresholdDays: Int = 7
    ) -> (hasConflict: Bool, daysDifference: Int) {
        guard let md = metadataDate, let pd = parsedDate else { return (false, 0) }
        let days = abs(
            Calendar.current
                .dateComponents([.day], from: Calendar.current.startOfDay(for: md),
                                to: Calendar.current.startOfDay(for: pd.date))
                .day ?? 0
        )
        return (days > thresholdDays, days)
    }

    // MARK: - Priority 1 — YYMMDD (e.g. "261231" → 31 Dec 2026)

    private static func p1_YYMMDD(_ stem: String) -> ParsedDate? {
        // Find isolated 6-digit runs (not part of a longer digit sequence)
        for seq in isolatedDigitRuns(from: stem, length: 6) {
            let yy = sub(seq, 0, 2)
            let mm = sub(seq, 2, 2)
            let dd = sub(seq, 4, 2)
            guard validMonth(mm), validDay(dd) else { continue }
            return build(year: 2000 + yy, month: mm, day: dd,
                         confidence: .high, format: "YYMMDD (priority 1)")
        }
        return nil
    }

    // MARK: - Priority 2 — YYYYMMDD (e.g. "20261231")

    private static func p2_YYYYMMDD(_ stem: String) -> ParsedDate? {
        for seq in isolatedDigitRuns(from: stem, length: 8) {
            let yyyy = sub(seq, 0, 4)
            let mm   = sub(seq, 4, 2)
            let dd   = sub(seq, 6, 2)
            guard validYear(yyyy), validMonth(mm), validDay(dd) else { continue }
            return build(year: yyyy, month: mm, day: dd,
                         confidence: .high, format: "YYYYMMDD")
        }
        return nil
    }

    // MARK: - Priority 3 — YYYY-MM-DD

    private static func p3_YYYYsepMMsepDD(_ sep: String, _ stem: String) -> ParsedDate? {
        let esc = NSRegularExpression.escapedPattern(for: sep)
        let pat = "(\\d{4})\(esc)(\\d{1,2})\(esc)(\\d{1,2})"
        guard let m = match(pat, stem) else { return nil }
        let yyyy = capture(m, 1, stem); let mm = capture(m, 2, stem); let dd = capture(m, 3, stem)
        guard validYear(yyyy), validMonth(mm), validDay(dd) else { return nil }
        return build(year: yyyy, month: mm, day: dd,
                     confidence: .high, format: "YYYY\(sep)MM\(sep)DD")
    }

    // MARK: - Priority 4 — YYYY_MM_DD (reuses p3 with "_")

    private static func p4_YYYYsepMMsepDD(_ sep: String, _ stem: String) -> ParsedDate? {
        p3_YYYYsepMMsepDD(sep, stem)
    }

    // MARK: - Priority 5 — YYYY MM DD (reuses p3 with " ")

    private static func p5_YYYYsepMMsepDD(_ sep: String, _ stem: String) -> ParsedDate? {
        p3_YYYYsepMMsepDD(sep, stem)
    }

    // MARK: - Priority 6 — YYYY MonthName D  (e.g. "2017 jun 2")

    private static func p6_YYYYMonthNameD(_ stem: String) -> ParsedDate? {
        let pat = "(\\d{4})[\\s_\\-]([a-zA-Z]{3,9})[\\s_\\-](\\d{1,2})"
        guard let m = match(pat, stem) else { return nil }
        let yyyy = capture(m, 1, stem)
        let mName = captureStr(m, 2, stem).lowercased()
        let dd   = capture(m, 3, stem)
        guard validYear(yyyy), let mm = monthNames[mName], validDay(dd) else { return nil }
        return build(year: yyyy, month: mm, day: dd,
                     confidence: .high, format: "YYYY MonthName D")
    }

    // MARK: - Priority 7 — D MonthName YYYY  (e.g. "2 June 2017")

    private static func p7_DMonthNameYYYY(_ stem: String) -> ParsedDate? {
        let pat = "(\\d{1,2})[\\s_\\-]([a-zA-Z]{3,9})[\\s_\\-](\\d{4})"
        guard let m = match(pat, stem) else { return nil }
        let dd   = capture(m, 1, stem)
        let mName = captureStr(m, 2, stem).lowercased()
        let yyyy = capture(m, 3, stem)
        guard validYear(yyyy), let mm = monthNames[mName], validDay(dd) else { return nil }
        return build(year: yyyy, month: mm, day: dd,
                     confidence: .high, format: "D MonthName YYYY")
    }

    // MARK: - Priority 8 — MonthName D YYYY  (e.g. "Jun 2 2017")

    private static func p8_MonthNameDYYYY(_ stem: String) -> ParsedDate? {
        let pat = "([a-zA-Z]{3,9})[\\s_\\-](\\d{1,2})[\\s_\\-](\\d{4})"
        guard let m = match(pat, stem) else { return nil }
        let mName = captureStr(m, 1, stem).lowercased()
        let dd   = capture(m, 2, stem)
        let yyyy = capture(m, 3, stem)
        guard validYear(yyyy), let mm = monthNames[mName], validDay(dd) else { return nil }
        return build(year: yyyy, month: mm, day: dd,
                     confidence: .high, format: "MonthName D YYYY")
    }

    // MARK: - Priority 9 — YYYYMM (partial, day = 1)

    private static func p9_YYYYMM(_ stem: String) -> ParsedDate? {
        // Only reached if p1 (YYMMDD) already failed for this 6-digit run,
        // meaning the first two digits weren't a valid YYMMDD month/day combo.
        // Now try reading it as YYYY+MM where the first four digits form a year.
        for seq in isolatedDigitRuns(from: stem, length: 6) {
            let yyyy = sub(seq, 0, 4)
            let mm   = sub(seq, 4, 2)
            guard validYear(yyyy), validMonth(mm) else { continue }
            return build(year: yyyy, month: mm, day: 1,
                         confidence: .low, format: "YYYYMM (year+month only)", isPartial: true)
        }
        return nil
    }

    // MARK: - Priority 10 — YYYY only

    private static func p10_YYYYonly(_ stem: String) -> ParsedDate? {
        for seq in isolatedDigitRuns(from: stem, length: 4) {
            let yyyy = sub(seq, 0, 4)
            guard validYear(yyyy) else { continue }
            return build(year: yyyy, month: 1, day: 1,
                         confidence: .low, format: "YYYY (year only)", isPartial: true)
        }
        return nil
    }

    // MARK: - Helpers

    /// Strip the file extension and return the base name.
    private static func fileStem(_ filename: String) -> String {
        URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent
    }

    /// Return all contiguous digit runs of exactly `length` digits that are
    /// not adjacent to other digits.
    private static func isolatedDigitRuns(from s: String, length: Int) -> [String] {
        var results: [String] = []
        let pattern = "(?<![0-9])(\\d{\(length)})(?![0-9])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(s.startIndex..., in: s)
        for m in regex.matches(in: s, range: nsRange) {
            if let r = Range(m.range(at: 1), in: s) {
                results.append(String(s[r]))
            }
        }
        return results
    }

    private static func match(_ pattern: String, _ s: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        else { return nil }
        return regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s))
    }

    private static func capture(_ m: NSTextCheckingResult, _ group: Int, _ s: String) -> Int {
        let r = m.range(at: group)
        guard r.location != NSNotFound, let range = Range(r, in: s) else { return 0 }
        return Int(s[range]) ?? 0
    }

    private static func captureStr(_ m: NSTextCheckingResult, _ group: Int, _ s: String) -> String {
        let r = m.range(at: group)
        guard r.location != NSNotFound, let range = Range(r, in: s) else { return "" }
        return String(s[range])
    }

    /// Extract `length` characters from `s` starting at `start` as an Int.
    private static func sub(_ s: String, _ start: Int, _ length: Int) -> Int {
        let si = s.index(s.startIndex, offsetBy: start, limitedBy: s.endIndex) ?? s.endIndex
        let ei = s.index(si, offsetBy: length, limitedBy: s.endIndex) ?? s.endIndex
        return Int(s[si..<ei]) ?? 0
    }

    private static func validYear(_ y: Int)  -> Bool { y >= 1900 && y <= 2099 }
    private static func validMonth(_ m: Int) -> Bool { m >= 1   && m <= 12   }
    private static func validDay(_ d: Int)   -> Bool { d >= 1   && d <= 31   }

    private static func build(
        year: Int, month: Int, day: Int,
        confidence: DateConfidence,
        format: String,
        isPartial: Bool = false
    ) -> ParsedDate? {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day
        c.hour = 0;    c.minute = 0;   c.second = 0
        guard let date = Calendar.current.date(from: c) else { return nil }
        return ParsedDate(date: date, confidence: confidence,
                          formatDescription: format, isPartial: isPartial)
    }
}
