import Foundation

public struct ParsedNote: Equatable, Sendable {
    public var title = ""
    public var due: Date?
    public var isDeadline = false
    public var isImportant = false
}

/// Turns one spoken sentence into a note.
/// shortcut: understands Italian and English only, add a language here when someone needs it.
public struct NoteParser: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) { self.calendar = calendar }

    private static let by = "(?:(entro|by|before|prima\\s+(?:di|del|delle|della|dell['’]))\\s+)?"
    private static let weekdays = [
        ["domenica", "sunday"], ["lunedì", "lunedi", "monday"], ["martedì", "martedi", "tuesday"],
        ["mercoledì", "mercoledi", "wednesday"], ["giovedì", "giovedi", "thursday"],
        ["venerdì", "venerdi", "friday"], ["sabato", "saturday"],
    ]
    private static let months = [
        ["gennaio", "january"], ["febbraio", "february"], ["marzo", "march"], ["aprile", "april"], ["maggio", "may"],
        ["giugno", "june"], ["luglio", "july"], ["agosto", "august"], ["settembre", "september"],
        ["ottobre", "october"], ["novembre", "november"], ["dicembre", "december"],
    ]

    public func parse(_ text: String, now: Date) -> ParsedNote {
        var s = Scanner(text)
        var result = ParsedNote()

        let exact = relativeTime(&s, now, &result)
        var day = exact == nil ? findDay(&s, now, &result) : nil
        if let exact, exact.dayOnly { day = Day(date: exact.date) }

        if let exact, !exact.dayOnly {
            result.due = exact.date
        } else {
            result.due = combine(day, findTime(&s, &result), now, isDeadline: result.isDeadline)
        }
        if result.due == nil { result.isDeadline = false }
        result.isImportant = findImportance(&s)

        _ = s.cut("^\\W*(?:ricordami|ricordarmi|remind me)\\s+(?:(?:di|che|to|that)\\s+)?")
        _ = s.cut("^\\W*(?:devo|i\\s+(?:have|need)\\s+to|i\\s+must)\\s+")
        result.title = Self.tidy(s.text)
        if result.title.isEmpty { result.title = Self.tidy(text) }
        return result
    }

    // MARK: - Days

    private struct Day { var date: Date; var hour: Int?; var isToday = false }

    /// "In an hour", "fra 20 minuti", "in 3 days".
    private func relativeTime(_ s: inout Scanner, _ now: Date, _ r: inout ParsedNote) -> (date: Date, dayOnly: Bool)? {
        let units = "(or[ae]|hours?|minut[oi]|minutes?|mins?|giorn[oi]|days?|settiman[ae]|weeks?)"
        let halfHour = "(?:fra|tra|in|entro)\\s+(?:mezz['’]\\s*ora|half\\s+an\\s+hour)"
        if s.cut(Self.word(halfHour)) != nil { return (now.addingTimeInterval(1800), false) }
        guard let m = s.cut(Self.word("(?:fra|tra|in)\\s+(un['’]|una|un|an|a|\\d+)\\s*" + units)) else { return nil }
        let n = Int(m[1] ?? "") ?? 1
        switch (m[2] ?? "").lowercased().prefix(1) {
        case "m": return (now.addingTimeInterval(Double(n) * 60), false)
        case "o", "h": return (now.addingTimeInterval(Double(n) * 3600), false)
        case "g", "d": return (calendar.date(byAdding: .day, value: n, to: now)!, true)
        default: return (calendar.date(byAdding: .day, value: 7 * n, to: now)!, true)
        }
    }

    private func findDay(_ s: inout Scanner, _ now: Date, _ r: inout ParsedNote) -> Day? {
        let by = Self.by + "(?:per\\s+|on\\s+)?"
        let today = calendar.startOfDay(for: now)
        func later(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }
        func deadline(_ m: [String?]) { if m[1] != nil { r.isDeadline = true } }

        if let m = s.cut(Self.word(by + "(the\\s+day\\s+after\\s+tomorrow|dopodomani|domani|oggi|stasera|stamattina|tomorrow|today|tonight)")) {
            deadline(m)
            switch m[2]!.lowercased() {
            case "domani", "tomorrow": return Day(date: later(1))
            case "oggi", "today": return Day(date: today, isToday: true)
            case "stasera", "tonight": return Day(date: today, hour: 20, isToday: true)
            case "stamattina": return Day(date: today, hour: 9, isToday: true)
            default: return Day(date: later(2))
            }
        }
        let names = Self.weekdays.flatMap { $0 }.joined(separator: "|")
        if let m = s.cut(Self.word(by + "(?:next\\s+|il\\s+|la\\s+)?(" + names + ")(?:\\s+prossim[oa])?")) {
            deadline(m)
            let target = Self.weekdays.firstIndex { $0.contains(m[2]!.lowercased()) }! + 1
            let ahead = (target - calendar.component(.weekday, from: now) + 7) % 7
            return Day(date: later(ahead == 0 ? 7 : ahead))
        }
        let monthNames = Self.months.flatMap { $0 }.joined(separator: "|")
        let article = "(?:il\\s+|l['’]\\s*|the\\s+)?"
        if let m = s.cut(Self.word(by + article + "(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+|di\\s+)?(" + monthNames + ")")),
            let date = nextDate(day: Int(m[2]!)!, month: month(m[3]!), now) { deadline(m); return Day(date: date) }
        if let m = s.cut(Self.word(by + "(" + monthNames + ")\\s+(?:the\\s+)?(\\d{1,2})(?:st|nd|rd|th)?")),
            let date = nextDate(day: Int(m[3]!)!, month: month(m[2]!), now) { deadline(m); return Day(date: date) }
        if let m = s.cut(Self.word(by + article + "(\\d{1,2})/(\\d{1,2})")),
            let date = nextDate(day: Int(m[2]!)!, month: Int(m[3]!)!, now) { deadline(m); return Day(date: date) }
        if let m = s.cut(Self.word(by + "(?:il\\s+|the\\s+)(\\d{1,2})(?:st|nd|rd|th)?")),
            let date = nextDate(day: Int(m[2]!)!, month: nil, now) { deadline(m); return Day(date: date) }
        return nil
    }

    private func month(_ name: String) -> Int { Self.months.firstIndex { $0.contains(name.lowercased()) }! + 1 }

    private func nextDate(day: Int, month: Int?, _ now: Date) -> Date? {
        let today = calendar.startOfDay(for: now)
        // Look ahead month by month, because "the 31st" doesn't exist in every month. Four years cover 29 February.
        for offset in 0..<49 {
            let c = calendar.dateComponents([.year, .month], from: today)
            let total = c.year! * 12 + c.month! - 1 + offset
            let wanted = DateComponents(year: total / 12, month: total % 12 + 1, day: day)
            if let month, wanted.month != month { continue }
            guard wanted.isValidDate(in: calendar), let date = calendar.date(from: wanted), date >= today else { continue }
            return date
        }
        return nil
    }

    // MARK: - Times

    private struct Time { var hour: Int; var minute: Int; var isFixed: Bool }

    private func findTime(_ s: inout Scanner, _ r: inout ParsedNote) -> Time? {
        if let m = s.cut(Self.word(Self.by + "(?:a\\s+|at\\s+)?(mezzogiorno|noon|mezzanotte|midnight)")) {
            if m[1] != nil { r.isDeadline = true }
            let noon = ["mezzogiorno", "noon"].contains(m[2]!.lowercased())
            return Time(hour: noon ? 12 : 23, minute: noon ? 0 : 59, isFixed: true)
        }
        let half = "(?:\\s+e\\s+(mezz[ao]|un\\s+quarto|\\d{1,2}))?"
        let suffix = "(?:\\s*(am|pm|a\\.m\\.|p\\.m\\.)|\\s+(?:di|del|della|in\\s+the)\\s+(mattina|mattino|pomeriggio|sera|notte|morning|afternoon|evening))?"
        let lead = "(?:(?:entro|by|before)\\s+)?(?:alle\\s+|le\\s+|delle\\s+|ore\\s+|at\\s+|all['’]\\s*)"
        let hour = "(\\d{1,2}|una)(?:[:.](\\d{2}))?"

        var match: [String?]?
        for pattern in [
            "(" + lead + ")" + hour + half + suffix,
            "(by\\s+|before\\s+)" + hour + half + suffix,
            "()(\\d{1,2})[:.](\\d{2})" + half + suffix,
            "()(\\d{1,2})()()\\s*(am|pm)()",
        ] where match == nil { match = s.cut(Self.word(pattern)) }

        if let m = match {
            let lead = (m[1] ?? "").lowercased()
            if ["entro", "by", "before", "delle"].contains(where: lead.hasPrefix) { r.isDeadline = true }
            var h = m[2]!.lowercased() == "una" ? 1 : Int(m[2]!)!
            var minute = Int(m[3] ?? "") ?? 0
            switch m[4]?.lowercased().prefix(2) {
            case "me": minute = 30
            case "un": minute = 15
            case let extra?: minute = Int(extra) ?? minute
            case nil: break
            }
            guard h <= 24, minute < 60 else { return nil }
            let ampm = (m[5] ?? "").lowercased().prefix(1)
            let part = (m[6] ?? findPartOfDay(&s) ?? "").lowercased()
            var isFixed = h > 12 || h == 0 || !ampm.isEmpty || !part.isEmpty
            if ampm == "p" || ["pomeriggio", "sera", "afternoon", "evening"].contains(part) {
                if h < 12 { h += 12 }
            } else if ampm == "a" || ["notte", "mattina", "mattino", "morning"].contains(part) {
                if h == 12 { h = 0 }
            } else if (1...7).contains(h) {
                h += 12  // a bare "2" means 14:00, as people say it
                isFixed = true
            }
            return Time(hour: h == 24 ? 0 : h, minute: minute, isFixed: isFixed)
        }
        switch findPartOfDay(&s) {
        case "mattina", "mattino", "morning": return Time(hour: 9, minute: 0, isFixed: true)
        case "pomeriggio", "afternoon": return Time(hour: 15, minute: 0, isFixed: true)
        case .some: return Time(hour: 20, minute: 0, isFixed: true)
        case nil: return nil
        }
    }

    private func findPartOfDay(_ s: inout Scanner) -> String? {
        s.cut(Self.word("(?:in\\s+the\\s+|di\\s+|del\\s+|nel\\s+|this\\s+)?(mattina|mattino|pomeriggio|sera|morning|afternoon|evening)"))?[1]?.lowercased()
    }

    private func combine(_ day: Day?, _ time: Time?, _ now: Date, isDeadline: Bool) -> Date? {
        guard day != nil || time != nil else { return nil }
        let today = calendar.startOfDay(for: now)
        func at(_ h: Int, _ m: Int, _ d: Date) -> Date { calendar.date(bySettingHour: h, minute: m, second: 0, of: d)! }

        guard let time else {
            // A day with no time: the end of a working day for a deadline, the morning for anything else.
            let base = at(day!.hour ?? (isDeadline ? 18 : 9), 0, day!.date)
            return base > now || !day!.isToday ? base : at(23, 0, day!.date)
        }
        var hour = time.hour
        if day?.hour == 20, hour < 12, !time.isFixed { hour += 12 }  // "stasera alle 9"
        let date = at(hour, time.minute, day?.date ?? today)
        guard date <= now, day == nil || day!.isToday else { return date }
        if !time.isFixed, hour < 12 {
            let evening = at(hour + 12, time.minute, today)
            if evening > now { return evening }
        }
        return day == nil ? calendar.date(byAdding: .day, value: 1, to: date)! : date
    }

    // MARK: - Importance and title

    private func findImportance(_ s: inout Scanner) -> Bool {
        let words = "(?:importantissim[oaei]|urgentissim[oa]|importante|urgente|important|urgent)"
        let strong = "(?:(?:è|e['’]|it['’]s|is)\\s+)?(?:molto\\s+|very\\s+|really\\s+)?"
        let end = "(?=\\s*(?:[.,;:!]|$))"
        if s.cut("(?:^|[\\s.,;])(?:non|not)\\s+(?:è\\s+)?" + strong + words + end) != nil { return false }
        return s.cut("(?:^|[\\s.,;])" + strong + words + end) != nil
    }

    private static func word(_ pattern: String) -> String { "(?<![\\p{L}\\d])" + pattern + "(?![\\p{L}\\d])" }

    private static func tidy(_ text: String) -> String {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+([.,;:!])", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "([.,;:])(?:\\s*[.,;:])+", with: "$1", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:"))
        return t.prefix(1).uppercased() + t.dropFirst()
    }
}

/// Text that patterns are cut out of, so what remains is the title.
private struct Scanner {
    var text: String

    init(_ text: String) { self.text = text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Removes the first match and returns its groups. Group 0 is the whole match.
    mutating func cut(_ pattern: String) -> [String?]? {
        let regex = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        guard let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        let groups = (0..<m.numberOfRanges).map { i -> String? in
            Range(m.range(at: i), in: text).map { String(text[$0]) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        text.replaceSubrange(Range(m.range, in: text)!, with: " ")
        return groups
    }
}
