import ServiceManagement
import SwiftUI
import StrilloCore

/// A centered panel over a dimmed screen.
struct Overlay<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
            content
                .font(.system(size: 15))
                .padding(EdgeInsets(top: 28, leading: 30, bottom: 26, trailing: 30))
                .frame(width: 600, alignment: .leading)
                .foregroundStyle(Theme.text)
                .background {
                    RoundedRectangle(cornerRadius: 34).fill(Theme.surface).shadow(color: .black.opacity(0.4), radius: 40, y: 24)
                }
        }
    }
}

/// Suggestions for a new time, and a field to say it.
struct TimePicker: View {
    var now: Date
    var offersNoTime = false
    var isInMouth = false
    var pick: (Date?) -> Void
    @State private var text = ""
    @State private var missed = false
    @FocusState private var isFocused: Bool

    private var options: [(String, Date)] {
        let calendar = Calendar.current
        func at(_ hour: Int, _ day: Date) -> Date { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)! }
        var list = [("In 15 minutes", now.addingTimeInterval(900)), ("In 1 hour", now.addingTimeInterval(3600))]
        if calendar.component(.hour, from: now) < 19 { list.append(("Tonight at \(When.time(at(20, now)))", at(20, now))) }
        let tomorrow = at(9, calendar.date(byAdding: .day, value: 1, to: now)!)
        list.append(("Tomorrow at \(When.time(tomorrow))", tomorrow))
        return list
    }

    var body: some View {
        VStack(alignment: isInMouth ? .center : .leading, spacing: 10) {
            Flow(centered: isInMouth) {
                ForEach(options, id: \.0) { label, date in Button(label) { pick(date) }.buttonStyle(.chip()) }
                if offersNoTime { Button("No time") { pick(nil) }.buttonStyle(.chip()) }
            }
            TextField("", text: $text, prompt: Text(missed ? "I didn't catch a time. Try tomorrow at 9" : "Or say when, like tomorrow at 9")
                .foregroundStyle(isInMouth ? Color(hex: 0x6a6a6a) : Theme.muted))
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .foregroundStyle(isInMouth ? Theme.ink : Theme.text)
                .background(isInMouth ? .white : Theme.surface, in: .rect(cornerRadius: 14))
                .overlay { if !isInMouth { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line, lineWidth: 1.5) } }
                .focused($isFocused)
                .onSubmit(submit)
                .accessibilityLabel("Say when")
        }
        .onAppear { isFocused = true }
    }

    private func submit() {
        if let date = NoteParser().parse(text, now: Date()).due, date > Date() { return pick(date) }
        text = ""
        missed = true
        isFocused = true
    }
}

/// Adds a note, or opens one to change it.
struct EditorView: View {
    var model: AppModel
    private let original: Note?
    @State private var note: Note
    @State private var sentence = ""
    @State private var isPicking = false
    @FocusState private var isFocused: Bool

    init(model: AppModel, note: Note? = nil) {
        self.model = model
        original = note
        _note = State(initialValue: note ?? Note(title: ""))
    }

    var body: some View {
        Overlay {
            VStack(alignment: .leading, spacing: 18) {
                if original == nil { adding } else { editing }
            }
        }
        .onAppear { isFocused = original == nil }
        .onExitCommand(perform: close)
    }

    @ViewBuilder private var adding: some View {
        field("What do you have to do?", $sentence)
            .onChange(of: sentence) {
                let parsed = NoteParser().parse(sentence, now: Date())
                note = Note(id: note.id, title: parsed.title, due: parsed.due, isDeadline: parsed.isDeadline, isImportant: parsed.isImportant)
                isPicking = false
            }
            .onSubmit(save)
        box {
            if note.title.isEmpty {
                Text("Say or type what you have to do, and when.")
            } else {
                Text(note.title).font(Theme.brand(24, 750)).fixedSize(horizontal: false, vertical: true)
                details
            }
        }
        HStack(spacing: 10) {
            Spacer()
            Button("Cancel", action: close).buttonStyle(.pill())
            Button("Save note", action: save).buttonStyle(.pill(.primary))
        }
    }

    @ViewBuilder private var editing: some View {
        field("Note", $note.title).onSubmit(close)
        TextField("", text: $note.details, prompt: Text("Details").foregroundStyle(Theme.muted), axis: .vertical)
            .textFieldStyle(.plain)
            .accessibilityLabel("Details")
        box { details }
        HStack(spacing: 10) {
            Button("Delete") {
                model.screen = .none
                if let original { model.delete(original) }
            }
            .buttonStyle(.pill(.danger))
            Spacer()
            Button("Close", action: close).buttonStyle(.pill())
            Button("Do it now") {
                keep()
                model.startDoing(note)
            }
            .buttonStyle(.pill(.primary))
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(label).foregroundStyle(Theme.muted), axis: .vertical)
            .textFieldStyle(.plain)
            .font(Theme.brand(26, 600))
            .lineLimit(1...5)
            .focused($isFocused)
            .accessibilityLabel(label)
    }

    private func box(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(EdgeInsets(top: 18, leading: 20, bottom: 18, trailing: 20))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.blue.opacity(0.18), in: .rect(cornerRadius: 22))
    }

    @ViewBuilder private var details: some View {
        Flow {
            Button(note.due.map(When.full) ?? "No time set") { isPicking.toggle() }.buttonStyle(.chip())
            Button(note.isImportant ? "Very important" : "Normal") { note.isImportant.toggle() }.buttonStyle(.chip(note.isImportant ? Theme.amber : nil))
            if note.due == nil {
                Button("Just a note") { note.isJustANote.toggle() }
                    .buttonStyle(.chip(note.isJustANote ? Theme.amber : nil))
                    .accessibilityAddTraits(note.isJustANote ? .isSelected : [])
            }
        }
        if isPicking {
            TimePicker(now: model.now, offersNoTime: true) { date in
                note.due = date
                note.isDeadline = false
                if date != nil { note.isJustANote = false }
                isPicking = false
            }
        }
        Text(When.plan(note, model.schedule, model.now)).fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        guard !note.title.isEmpty else { return isFocused = true }
        guard model.save(note) else { return }
        model.screen = .none
        model.show("Saved: \(note.title)")
    }

    /// Keeps the changes made to an open note.
    private func keep() {
        guard let original else { return }
        note.title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if note.title.isEmpty { note.title = original.title }
        if note.due != original.due { note.snoozedUntil = nil }
        model.save(note)
    }

    private func close() {
        keep()
        model.screen = .none
    }
}

struct FinishedView: View {
    var model: AppModel

    var body: some View {
        Overlay {
            VStack(alignment: .leading, spacing: 18) {
                Text("Finished notes").font(Theme.brand(24, 750))
                if model.finished.isEmpty {
                    Text("Notes you finish appear here.")
                } else if model.finished.count > 7 {
                    ScrollView { rows }.frame(height: 440)
                } else {
                    rows
                }
                HStack {
                    Spacer()
                    Button("Close") { model.screen = .none }.buttonStyle(.pill(.primary))
                }
            }
        }
        .onExitCommand { model.screen = .none }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.finished) { note in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.title)
                        Text(When.full(note.date)).font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button("Put back") { model.putBack(note.id) }.buttonStyle(.pill(.outline, height: 40))
                }
                .padding(.vertical, 12)
                .overlay(alignment: .top) { if note.id != model.finished.first?.id { Theme.line.frame(height: 1) } }
            }
        }
    }
}

struct HelloView: View {
    var model: AppModel
    @State private var opensAtLogin = true

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 124, height: 124).accessibilityHidden(true)
            Text("I'll yell until you do it").font(Theme.brand(36, 800))
            VStack(spacing: 0) {
                row("Let Strillo use Reminders", "Your notes are saved there, so they reach your iPhone.", isFirst: true) {
                    switch model.access {
                    case .granted: Text("Allowed").fontWeight(.semibold).foregroundStyle(Color(light: NSColor(hex: 0x14713c), dark: NSColor(hex: 0x7fd8a0)))
                    case .unknown: Button("Allow") { Task { await model.requestAccess() } }.buttonStyle(.pill(.primary, height: 36, size: 14))
                    case .denied: Button("Open System Settings") { openReminderSettings() }.buttonStyle(.pill(.primary, height: 36, size: 14))
                    }
                }
                row("Open when the Mac starts") { Toggle("Open when the Mac starts", isOn: $opensAtLogin).labelsHidden() }
                row("Hear how loud it gets") { Button("Yell at me") { model.testYell() }.buttonStyle(.pill(.outline, height: 36, size: 14)) }
            }
            Button("Add your first note") {
                setLoginItem()
                model.closeHello(andAdd: true)
            }
            .buttonStyle(.pill(.primary))
            .disabled(model.access == .unknown)
            .opacity(model.access == .unknown ? 0.4 : 1)
        }
        .font(.system(size: 15))
        .padding(34)
        .frame(width: 560)
        .foregroundStyle(Theme.text)
        .background(Theme.surface)
    }

    private func row(_ title: String, _ detail: String? = nil, isFirst: Bool = false, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.system(size: 12.5)).foregroundStyle(Theme.muted) }
            }
            Spacer()
            control()
        }
        .frame(minHeight: 56)
        .overlay(alignment: .top) { if !isFirst { Theme.line.frame(height: 1) } }
    }

    private func setLoginItem() {
        do {
            if opensAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Unregistering an app that was never registered also lands here, and there's nothing to fix then.
            if opensAtLogin { model.show("Strillo couldn't set itself to open when the Mac starts: \(error.localizedDescription)") }
        }
    }
}
