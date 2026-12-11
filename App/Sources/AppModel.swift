import AppKit
import Observation
import StrilloCore

/// What Strillo remembers about a note beyond what the store keeps.
struct NoteState: Codable, Equatable {
    /// When the note last yelled, or was created or changed. The next yell counts from here.
    var lastHandled: Date
    var level = 0
    var isDeadline = false
    var isJustANote = false
    var snoozedUntil: Date?
    /// The top left corner of the note, where the user dragged it.
    var position: CGPoint?
}

@Observable final class AppModel {
    enum Screen: Equatable { case none, hello, add, open(Note.ID), finished, morning }

    struct Yell: Equatable {
        var note: Note
        var level: Int
        var lastSpoke: Date
        /// Puts the yell back where it was if a call interrupts it.
        var handledBefore: Date
        var isPickingTime = false
        var isTest = false
    }

    struct Doing: Codable, Equatable {
        var noteID: Note.ID
        var startedAt: Date
        var askAt: Date
    }

    struct Toast: Equatable {
        var id = UUID()
        var text: String
        var undo: (() -> Void)?
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
    }

    static let speakEvery: TimeInterval = 60

    private(set) var notes: [Note] = []
    private(set) var finished: [FinishedNote] = []
    private(set) var now = Date()
    private(set) var access: Access
    /// The app using the microphone, when one is.
    private(set) var caller: String?
    var isOnCall: Bool { preferences.waitsDuringCalls && caller != nil }
    private(set) var isAsking = false
    private(set) var toast: Toast?
    var yell: Yell?
    var screen = Screen.none
    /// The sleeping note is a small face until it's clicked.
    var isPileOpen = false
    /// Its bottom right corner, where the user dragged it.
    var pilePosition: CGPoint? { didSet { remember("pile", pilePosition) } }
    private(set) var doing: Doing? { didSet { remember("doing", doing) } }
    private(set) var states: [Note.ID: NoteState] { didSet { remember("notes", states) } }

    var preferences: Preferences {
        didSet {
            remember("preferences", preferences)
            apply(preferences, before: oldValue)
        }
    }

    var schedule: YellSchedule { YellSchedule(quiet: QuietHours(start: preferences.quietFrom, end: preferences.quietTo)) }
    private var askAfter: TimeInterval { TimeInterval(preferences.askAfterMinutes * 60) }
    @ObservationIgnored let voice = Voice()
    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isLocked = false
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var toastEnds: Task<Void, Never>?

    init(store: NoteStore, defaults: UserDefaults) {
        self.store = store
        self.defaults = defaults
        access = store.access
        states = Self.recall("notes", defaults) ?? [:]
        doing = Self.recall("doing", defaults)
        pilePosition = Self.recall("pile", defaults)
        preferences = Self.recall("preferences", defaults) ?? Preferences()
        apply(preferences, before: nil)
        store.onChange = { [weak self] in Task { await self?.reload() } }
    }

    func start() {
        if !defaults.bool(forKey: "saidHello") || access == .unknown { screen = .hello }
        timer = .scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        let center = DistributedNotificationCenter.default()
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            center.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isLocked = locked
                    if locked { self?.voice.hush() }
                    self?.tick()
                    if !locked { self?.askAboutUntimed() }
                }
            }
        }
        Task {
            await reload()
            tick()
            askAboutUntimed()
        }
    }

    private func apply(_ new: Preferences, before old: Preferences?) {
        voice.loudest = Float(new.loudest)
        voice.prefersSergeant = new.voice == .sergeant
        store.listName = new.list
        if let old, old.list != new.list { Task { await reload() } }
    }

    // MARK: - Reading notes

    func reload() async {
        access = store.access
        guard let loaded = await store.load() else { return }
        now = Date()
        notes = loaded.map(complete).sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
        hasLoaded = true
        if let id = doing?.noteID, note(id) == nil { doing = nil; isAsking = false }
        if let y = yell, !y.isTest, note(y.note.id) == nil { endYell() }
        if case .open(let id) = screen, note(id) == nil { screen = .none }
        finished = await store.finished()
        prepareYells()
    }

    private static var testTitle: String { String(localized: "This is how I yell") }

    /// Has the sergeant record what he'll have to yell.
    private func prepareYells() {
        guard !voice.isMuted else { return }
        voice.sergeant.prepare(notes.filter { $0.due != nil && !$0.isJustANote }.map(\.title) + [Self.testTitle])
    }

    func getSergeant() async {
        do {
            try await voice.sergeant.download()
            prepareYells()
            show(String(localized: "The sergeant is ready"))
        } catch {
            show(String(localized: "The sergeant's voice didn't download: \(error.localizedDescription)"))
        }
    }

    /// Adds what the store doesn't know. A note that was added on the iPhone gets its sentence read here.
    private func complete(_ stored: Note) -> Note {
        var note = stored
        if let state = states[note.id] {
            note.isDeadline = state.isDeadline
            note.isJustANote = state.isJustANote
            note.snoozedUntil = state.snoozedUntil
            return note
        }
        var state = NoteState(lastHandled: now, isDeadline: note.isDeadline, isJustANote: note.isJustANote)
        if note.due == nil {
            let parsed = NoteParser().parse(note.title, now: now)
            if parsed.due != nil || parsed.isImportant {
                note.title = parsed.title
                note.due = parsed.due
                note.isDeadline = parsed.isDeadline
                note.isImportant = note.isImportant || parsed.isImportant
                state.isDeadline = parsed.isDeadline
            }
        }
        states[note.id] = state
        if note != stored { attempt { _ = try store.save(note, alertAt: schedule.next(for: note, after: now)) } }
        return note
    }

    func note(_ id: Note.ID) -> Note? { notes.first { $0.id == id } }

    var doingNote: Note? { doing.flatMap { note($0.noteID) } }

    /// Notes big enough to sit on the screen by themselves.
    var imminent: [Note] { doingNote != nil ? [] : notes.filter { $0.urgency(at: now) > .calm } }

    /// Notes that share the sleeping note.
    /// Notes with no time that can still interrupt, which the first unlock of the day asks about.
    var untimed: [Note] { notes.filter { $0.due == nil && !$0.isJustANote } }

    var waiting: [Note] {
        if let doingNote { return notes.filter { $0.id != doingNote.id } }
        return notes.filter { $0.urgency(at: now) == .calm }
    }

    // MARK: - Changing notes

    /// Saves a new or changed note. Returns false when it couldn't be saved.
    @discardableResult func save(_ note: Note) -> Bool {
        let old = self.note(note.id)
        guard note != old else { return true }
        return attempt {
            let id = try store.save(note, alertAt: note.isJustANote ? nil : schedule.next(for: note, after: now))
            var state = states[id] ?? NoteState(lastHandled: now)
            if old == nil || old?.due != note.due || old?.snoozedUntil != note.snoozedUntil { state.lastHandled = Date() }
            if old?.due != note.due { state.level = 0 }
            state.isDeadline = note.isDeadline
            state.isJustANote = note.isJustANote
            state.snoozedUntil = note.snoozedUntil
            states[id] = state
            Task { await reload() }
        }
    }

    func delete(_ note: Note) {
        attempt {
            try store.delete(note.id)
            notes.removeAll { $0.id == note.id }
            if doing?.noteID == note.id { doing = nil; isAsking = false }
            show(String(localized: "Deleted: \(note.title)")) { self.save(note) }
        }
    }

    func finish(_ note: Note) {
        attempt {
            try store.setFinished(note.id, true)
            notes.removeAll { $0.id == note.id }
            if doing?.noteID == note.id { doing = nil; isAsking = false }
            endYell()
            show(String(localized: "Finished: \(note.title)")) { self.putBack(note.id) }
            Task { await reload() }
        }
    }

    func putBack(_ id: Note.ID) {
        attempt {
            try store.setFinished(id, false)
            states[id]?.lastHandled = Date()
            finished.removeAll { $0.id == id }
            Task { await reload() }
        }
    }

    func startDoing(_ note: Note) {
        endYell()
        screen = .none
        isAsking = false
        states[note.id]?.level = 0
        doing = Doing(noteID: note.id, startedAt: Date(), askAt: Date().addingTimeInterval(askAfter))
    }

    func keepDoing() {
        doing?.askAt = Date().addingTimeInterval(askAfter)
        isAsking = false
    }

    func stopDoing() {
        if let id = doing?.noteID { states[id]?.lastHandled = Date() }
        doing = nil
        isAsking = false
    }

    func move(_ id: Note.ID, to position: CGPoint) { states[id]?.position = position }

    // MARK: - Yelling

    func tick(at date: Date = Date()) {
        now = date
        access = store.access
        caller = Microphone.caller
        guard !isLocked else { return }

        if let current = yell {
            if current.isTest { return }
            if isOnCall || schedule.quiet.contains(now, calendar: .current) {
                states[current.note.id]?.lastHandled = current.handledBefore
                endYell()
            } else if now.timeIntervalSince(current.lastSpoke) >= Self.speakEvery * (current.isPickingTime ? 3 : 1) {
                speak(level: current.level + 1)
            }
            return
        }
        if let doing {
            if now >= doing.askAt { isAsking = true }
            return
        }
        guard hasLoaded, access == .granted, screen == .none, !isOnCall else { return }
        if let note = schedule.dueNow(notes, at: now, lastHandled: states.mapValues(\.lastHandled)) { begin(note) }
    }

    func begin(_ note: Note) {
        let state = states[note.id] ?? NoteState(lastHandled: now)
        yell = Yell(note: note, level: 1, lastSpoke: now, handledBefore: state.lastHandled)
        states[note.id]?.lastHandled = now
        speak(level: state.level + 1)
    }

    /// Goes quiet while the user says when, so the yell doesn't end up in the dictation.
    func pickTime() {
        voice.hush()
        yell?.isPickingTime = true
    }

    /// Plays a yell without taking over the screen, for the settings.
    func listen() { voice.yell(Self.testTitle, level: 2) }

    func testYell() {
        yell = Yell(note: Note(title: Self.testTitle), level: 1, lastSpoke: now, handledBefore: now, isTest: true)
        speak(level: 1)
    }

    private func speak(level: Int) {
        guard let current = yell else { return }
        let level = min(level, 3)
        yell?.level = level
        yell?.lastSpoke = now
        if !current.isTest { states[current.note.id]?.level = level }
        voice.yell(current.note.title, level: level)
    }

    func endYell() {
        voice.hush()
        yell = nil
    }

    /// Closes the yell without choosing anything. It comes back in 10 minutes.
    func emergencyExit() {
        if let id = yell?.note.id { states[id]?.lastHandled = Date() }
        endYell()
    }

    func later(_ date: Date) {
        guard let y = yell else { return }
        endYell()
        guard !y.isTest else { return }
        var note = y.note
        note.snoozedUntil = date
        guard save(note) else { return }
        let time = schedule.next(for: note, after: Date()) ?? date
        let today = Calendar.current.isDateInToday(time)
        show(today ? String(localized: "\(note.title) yells again at \(When.time(time))") : String(localized: "\(note.title) yells again on \(When.full(time))"))
    }

    // MARK: - Screens

    /// Once a day, at the first unlock, asks when the notes without a time will get done.
    func askAboutUntimed() {
        let today = Calendar.current.startOfDay(for: Date())
        let asked = defaults.object(forKey: "askedOn") as? Date
        guard hasLoaded, access == .granted, yell == nil, doing == nil, screen == .none, !isOnCall, !untimed.isEmpty,
              !schedule.quiet.contains(Date(), calendar: .current), asked.map({ $0 < today }) ?? true else { return }
        defaults.set(Date(), forKey: "askedOn")
        screen = .morning
    }

    /// Gives a note from the morning question a time. Nothing else about it changes.
    func plan(_ note: Note, at date: Date) {
        var note = note
        note.due = date
        note.isDeadline = false
        save(note)
    }

    func makeJustANote(_ note: Note) {
        var note = note
        note.isJustANote = true
        save(note)
    }

    func add() {
        guard yell == nil else { return }
        isPileOpen = false
        screen = access == .granted ? .add : .hello
    }

    func closeHello(andAdd: Bool = false) {
        if access != .unknown { defaults.set(true, forKey: "saidHello") }
        screen = andAdd && access == .granted ? .add : .none
    }

    func listNames() -> [String] { store.listNames() }

    func requestAccess() async {
        await store.requestAccess()
        await reload()
    }

    func show(_ text: String, undo: (() -> Void)? = nil) {
        toast = Toast(text: text, undo: undo)
        toastEnds?.cancel()
        toastEnds = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { toast = nil }
        }
    }

    func undo() {
        toast?.undo?()
        toast = nil
    }

    // MARK: - Helpers

    /// Runs something that can fail, and says so if it does.
    @discardableResult private func attempt(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            return true
        } catch {
            show(String(localized: "That didn't work: \(error.localizedDescription)"))
            return false
        }
    }

    private func remember<T: Encodable>(_ key: String, _ value: T?) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }

    private static func recall<T: Decodable>(_ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
