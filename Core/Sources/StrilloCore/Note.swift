import Foundation

public struct Note: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var details: String
    public var due: Date?
    /// "By tomorrow at 2" is a deadline and yells early. "Tomorrow at 2" yells at 2.
    public var isDeadline: Bool
    public var isImportant: Bool
    /// "Just a note": stays visible and never interrupts.
    public var isJustANote: Bool
    public var snoozedUntil: Date?

    public init(
        id: String = UUID().uuidString, title: String, details: String = "", due: Date? = nil,
        isDeadline: Bool = false, isImportant: Bool = false, isJustANote: Bool = false, snoozedUntil: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.due = due
        self.isDeadline = isDeadline
        self.isImportant = isImportant
        self.isJustANote = isJustANote
        self.snoozedUntil = snoozedUntil
    }

    public func urgency(at now: Date) -> Urgency {
        guard let due else { return .calm }
        let left = due.timeIntervalSince(now)
        if left <= 30 * 60 { return .urgent }
        if left <= 3 * 3600 { return .soon }
        if left <= 24 * 3600 { return .today }
        return .calm
    }
}

public enum Urgency: Int, Comparable, Sendable {
    case calm, today, soon, urgent

    public static func < (a: Urgency, b: Urgency) -> Bool { a.rawValue < b.rawValue }
}
