import Foundation

/// The hours when nothing yells, in minutes after midnight. Equal values mean it never goes quiet.
public struct QuietHours: Equatable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int = 0, end: Int = 8 * 60) {
        self.start = start
        self.end = end
    }

    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        let m = minute(date, calendar)
        return start < end ? (start..<end).contains(m) : start > end && (m >= start || m < end)
    }

    /// An hour before the quiet period that contains `date` begins.
    func eveningBefore(_ date: Date, calendar: Calendar) -> Date {
        var day = calendar.startOfDay(for: date)
        if start > end, minute(date, calendar) < end { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        return clock(start, on: day, calendar).addingTimeInterval(-3600)
    }

    /// When the quiet period that contains `date` is over.
    func wakeUp(after date: Date, calendar: Calendar) -> Date {
        var day = calendar.startOfDay(for: date)
        if start > end, minute(date, calendar) >= start { day = calendar.date(byAdding: .day, value: 1, to: day)! }
        return clock(end, on: day, calendar)
    }

    private func minute(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return c.hour! * 60 + c.minute!
    }

    private func clock(_ minutes: Int, on day: Date, _ calendar: Calendar) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)!
    }
}

public struct YellSchedule: Sendable {
    public static let repeatEvery: TimeInterval = 10 * 60

    public var quiet: QuietHours
    public var calendar: Calendar

    public init(quiet: QuietHours = QuietHours(), calendar: Calendar = .current) {
        self.quiet = quiet
        self.calendar = calendar
    }

    /// The yells a note gets before it starts repeating. One that would land in the quiet hours moves to the evening before.
    public func planned(for note: Note) -> [Date] {
        guard let due = note.due else { return [] }
        let hoursBefore: [Double] = note.isDeadline ? (note.isImportant ? [5, 2, 1] : [1]) : [0]
        let dates = hoursBefore.map { hours -> Date in
            let date = due.addingTimeInterval(-hours * 3600)
            return quiet.contains(date, calendar: calendar) ? quiet.eveningBefore(date, calendar: calendar) : date
        }
        return Set(dates).sorted()
    }

    /// The next time a note yells, given when it last yelled or was created.
    public func next(for note: Note, after last: Date) -> Date? {
        if note.due == nil && note.snoozedUntil == nil { return nil }
        if let snooze = note.snoozedUntil, snooze > last { return awake(snooze) }
        if let date = planned(for: note).first(where: { $0 > last }) { return date }
        return awake(last.addingTimeInterval(Self.repeatEvery))
    }

    /// The note that should interrupt now: of those whose time has come, the one due first.
    public func dueNow(_ notes: [Note], at now: Date, lastHandled: [Note.ID: Date]) -> Note? {
        if quiet.contains(now, calendar: calendar) { return nil }
        return notes
            .filter { note in
                guard !note.isJustANote, let last = lastHandled[note.id], let next = next(for: note, after: last) else { return false }
                return next <= now
            }
            .min { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    private func awake(_ date: Date) -> Date {
        quiet.contains(date, calendar: calendar) ? quiet.wakeUp(after: date, calendar: calendar) : date
    }
}
