import EventKit
import Foundation
import StrilloCore

struct FinishedNote: Identifiable, Equatable {
    var id: String
    var title: String
    var date: Date
}

enum Access { case unknown, granted, denied }

/// Where notes are kept. A store holds the title, details, time and importance; AppModel remembers the rest.
protocol NoteStore: AnyObject {
    var access: Access { get }
    var onChange: (() -> Void)? { get set }
    /// The Reminders list that holds the notes.
    var listName: String { get set }
    func listNames() -> [String]
    func requestAccess() async
    /// Nil when the notes couldn't be read.
    func load() async -> [Note]?
    func finished() async -> [FinishedNote]
    /// Saves a note and returns its id, which is new if the note was.
    func save(_ note: Note, alertAt: Date?) throws -> String
    func setFinished(_ id: String, _ finished: Bool) throws
    func delete(_ id: String) throws
}

final class RemindersStore: NoteStore {
    var onChange: (() -> Void)?
    var listName = Preferences.defaultList
    private let store = EKEventStore()

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { self.onChange?() }
        }
    }

    var access: Access {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }

    func requestAccess() async {
        // A refusal shows up in `access`, so the error itself adds nothing.
        _ = try? await store.requestFullAccessToReminders()
        store.reset()
    }

    func load() async -> [Note]? {
        guard access == .granted else { return nil }
        guard let list = existingList else { return [] }
        let found = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        return await fetch(found) { reminder in
            var due: Date?
            if let parts = reminder.dueDateComponents, let date = Calendar.current.date(from: parts) {
                due = parts.hour == nil ? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) : date
            }
            return Note(id: reminder.calendarItemIdentifier, title: reminder.title ?? "", details: reminder.notes ?? "", due: due, isImportant: (1...4).contains(reminder.priority))
        }
    }

    func finished() async -> [FinishedNote] {
        guard access == .granted, let list = existingList else { return [] }
        let month = Date().addingTimeInterval(-30 * 86400)
        let found = store.predicateForCompletedReminders(withCompletionDateStarting: month, ending: nil, calendars: [list])
        return await (fetch(found) { FinishedNote(id: $0.calendarItemIdentifier, title: $0.title ?? "", date: $0.completionDate ?? .distantPast) } ?? [])
            .sorted { $0.date > $1.date }
    }

    func save(_ note: Note, alertAt: Date?) throws -> String {
        let reminder = find(note.id) ?? EKReminder(eventStore: store)
        if reminder.calendar == nil { reminder.calendar = try list() }
        reminder.title = note.title
        reminder.notes = note.details.isEmpty ? nil : note.details
        reminder.priority = note.isImportant ? 1 : 0
        reminder.dueDateComponents = note.due.map { Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
        // The alarm is what makes the iPhone notify.
        reminder.alarms = alertAt.map { [EKAlarm(absoluteDate: $0)] }
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    func setFinished(_ id: String, _ finished: Bool) throws {
        guard let reminder = find(id) else { return }
        reminder.isCompleted = finished
        try store.save(reminder, commit: true)
    }

    func delete(_ id: String) throws {
        guard let reminder = find(id) else { return }
        try store.remove(reminder, commit: true)
    }

    private func find(_ id: String) -> EKReminder? { store.calendarItem(withIdentifier: id) as? EKReminder }

    func listNames() -> [String] { access == .granted ? store.calendars(for: .reminder).map(\.title).sorted() : [] }

    private var existingList: EKCalendar? { store.calendars(for: .reminder).first { $0.title == listName } }

    private func list() throws -> EKCalendar {
        if let list = existingList { return list }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listName
        list.source = store.defaultCalendarForNewReminders()?.source
        list.cgColor = CGColor(red: 1, green: 0.32, blue: 0.26, alpha: 1)
        try store.saveCalendar(list, commit: true)
        return list
    }

    private func fetch<T: Sendable>(_ predicate: NSPredicate, _ read: @escaping @Sendable (EKReminder) -> T) async -> [T]? {
        await withCheckedContinuation { done in
            store.fetchReminders(matching: predicate) { @Sendable reminders in done.resume(returning: reminders?.map(read)) }
        }
    }
}

/// Keeps notes only while the app runs, for the demo and for screenshots.
final class MemoryStore: NoteStore {
    let access = Access.granted
    var onChange: (() -> Void)?
    var listName = Preferences.defaultList
    func listNames() -> [String] { [listName] }
    private var notes: [String: Note]
    private var done: [FinishedNote] = []

    init(_ notes: [Note]) { self.notes = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0) }) }

    func requestAccess() async {}
    func load() async -> [Note]? { notes.values.filter { n in !done.contains { $0.id == n.id } } }
    func finished() async -> [FinishedNote] { done.reversed() }
    func save(_ note: Note, alertAt: Date?) -> String { notes[note.id] = note; return note.id }
    func delete(_ id: String) { notes[id] = nil }

    func setFinished(_ id: String, _ finished: Bool) {
        done.removeAll { $0.id == id }
        if finished, let note = notes[id] { done.append(FinishedNote(id: id, title: note.title, date: Date())) }
    }

    static let demo: [Note] = {
        func later(_ hours: Double) -> Date { Date().addingTimeInterval(hours * 3600) }
        return [
            Note(title: "Write to the club", details: "Ask for the room and say how many we are.", due: later(0.4), isDeadline: true, isImportant: true),
            Note(title: "Call the school office", due: later(2.2), isDeadline: true),
            Note(title: "Return the calculus book", due: later(7)),
            Note(title: "Answer Marta", due: later(20)),
            Note(title: "Hand in the chemistry report", due: later(80), isDeadline: true, isImportant: true),
            Note(title: "Buy milk"),
            Note(title: "Change the light bulb"),
            Note(title: "Video about old fonts", isJustANote: true),
        ]
    }()
}
