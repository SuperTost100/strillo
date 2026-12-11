import ServiceManagement
import SwiftUI
import StrilloCore

/// What the user can change in the settings window.
struct Preferences: Codable, Equatable {
    enum VoiceChoice: String, Codable { case sergeant, system }

    static let defaultList = "Strillo"

    /// The quiet hours, in minutes after midnight.
    var quietFrom = 0
    var quietTo = 8 * 60
    var voice = VoiceChoice.sergeant
    var loudest = 1.0
    var waitsDuringCalls = true
    var askAfterMinutes = 25
    var list = defaultList

    init() {}

    /// A setting added in a later version takes its default instead of throwing the others away.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = Preferences()
        quietFrom = try c.decodeIfPresent(Int.self, forKey: .quietFrom) ?? base.quietFrom
        quietTo = try c.decodeIfPresent(Int.self, forKey: .quietTo) ?? base.quietTo
        voice = (try? c.decodeIfPresent(VoiceChoice.self, forKey: .voice)) ?? base.voice
        loudest = try c.decodeIfPresent(Double.self, forKey: .loudest) ?? base.loudest
        waitsDuringCalls = try c.decodeIfPresent(Bool.self, forKey: .waitsDuringCalls) ?? base.waitsDuringCalls
        askAfterMinutes = try c.decodeIfPresent(Int.self, forKey: .askAfterMinutes) ?? base.askAfterMinutes
        list = try c.decodeIfPresent(String.self, forKey: .list) ?? base.list
    }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool, model: AppModel) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Unregistering an app that was never registered also lands here, and there's nothing to fix then.
            if on { model.show(String(localized: "Strillo couldn't set itself to open when the Mac starts: \(error.localizedDescription)")) }
        }
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var opensAtLogin = LoginItem.isOn
    @State private var lists: [String] = []

    var body: some View {
        Form {
            Section("Sleep") {
                DatePicker("Stay quiet from", selection: clock(\.quietFrom), displayedComponents: .hourAndMinute)
                DatePicker("to", selection: clock(\.quietTo), displayedComponents: .hourAndMinute)
            }
            Section("Yelling") {
                LabeledContent("Voice") {
                    HStack {
                        Picker("Voice", selection: $model.preferences.voice) {
                            Text("The sergeant").tag(Preferences.VoiceChoice.sergeant)
                            Text("The Mac's voice, distorted").tag(Preferences.VoiceChoice.system)
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button("Listen") { model.listen() }
                    }
                }
                if model.preferences.voice == .sergeant { sergeant }
                LabeledContent("Loudest volume") {
                    Slider(value: $model.preferences.loudest, in: 0.2...1).frame(width: 160).accessibilityLabel("Loudest volume")
                }
                Toggle(isOn: $model.preferences.waitsDuringCalls) {
                    Text("Wait while I'm on a call")
                    Text("When another app uses the microphone.")
                }
                Picker("Ask if I've finished after", selection: $model.preferences.askAfterMinutes) {
                    Text("25 minutes").tag(25)
                    Text("45 minutes").tag(45)
                    Text("1 hour").tag(60)
                }
            }
            Section("Shortcuts") {
                LabeledContent("Add a note", value: "⌃ ⌥ N")
                LabeledContent("Emergency exit", value: "⌃ ⌥ ⌘ Esc")
            }
            Section("General") {
                Toggle("Open when the Mac starts", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { LoginItem.set(opensAtLogin, model: model) }
                Picker("Reminders list", selection: $model.preferences.list) {
                    // The list is made when the first note is saved, so it may not exist yet.
                    ForEach(Array(Set(lists + [model.preferences.list])).sorted(), id: \.self) { Text($0).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { lists = model.listNames() }
    }

    @ViewBuilder private var sergeant: some View {
        if !Sergeant.canRun {
            Text("The sergeant needs a Mac with 16 GB of memory, so this Mac uses its own voice.").foregroundStyle(.secondary)
        } else {
            switch model.voice.sergeant.state {
            case .missing:
                LabeledContent {
                    Button("Download") { Task { await model.getSergeant() } }
                } label: {
                    Text("Get the sergeant's voice")
                    Text("2 GB, made on this Mac. Until then, Strillo uses the Mac's voice.")
                }
            case .downloading(let done):
                LabeledContent("Getting the sergeant's voice") { ProgressView(value: done).frame(width: 160) }
            case .ready:
                EmptyView()
            }
        }
    }

    /// A time of day for a number of minutes after midnight.
    private func clock(_ key: WritableKeyPath<Preferences, Int>) -> Binding<Date> {
        Binding {
            let minutes = model.preferences[keyPath: key]
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.preferences[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }
}

/// Once a day, at the first unlock: when will the notes without a time get done?
struct MorningView: View {
    var model: AppModel
    @State private var picking: Note.ID?
    @Environment(\.colorScheme) private var scheme

    private var ink: Color { scheme == .dark ? Color(hex: 0xe8f0ff) : Theme.ink }

    var body: some View {
        let notes = model.untimed
        VStack(spacing: 22) {
            FaceView(mood: notes.isEmpty ? .happy : .asleep, ink: ink).frame(width: 130)
            Text(notes.isEmpty ? String(localized: "Every note has a plan") : String(localized: "When will you do these?"))
                .font(Theme.brand(52, 800))
                .multilineTextAlignment(.center)
            if notes.count > 6 {
                ScrollView { cards(notes) }.frame(maxWidth: 960, maxHeight: 520)
            } else {
                cards(notes)
            }
            Button(notes.isEmpty ? String(localized: "Close") : String(localized: "Ask me tomorrow")) { model.screen = .none }
                .buttonStyle(.pill(scheme == .dark ? .white : .ink))
                .keyboardShortcut(.cancelAction)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(ink)
        .background(scheme == .dark ? Color(hex: 0x15233a) : Color(hex: 0xbcd8ff))
    }

    private func cards(_ notes: [Note]) -> some View {
        // One column per note, up to three, so a few notes fill the row.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: min(max(notes.count, 1), 3)), spacing: 14) {
            ForEach(notes) { card($0) }
        }
        .frame(maxWidth: 960)
    }

    private func card(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(note.title).font(Theme.brand(21, 700)).fixedSize(horizontal: false, vertical: true)
            if picking == note.id {
                TimePicker(now: model.now) { date in
                    picking = nil
                    if let date { model.plan(note, at: date) }
                }
                Button("Back") { picking = nil }.buttonStyle(.pill(height: 40, size: 14))
            } else {
                Flow(spacing: 6) {
                    Button("Do it now") { model.startDoing(note) }.buttonStyle(.pill(.primary, height: 40, size: 14))
                    Button("Pick a time") { picking = note.id }.buttonStyle(.pill(.outline, height: 40, size: 14))
                    Button("Just a note") { model.makeJustANote(note) }.buttonStyle(.pill(height: 40, size: 14))
                    Button("Delete") { model.delete(note) }.buttonStyle(.pill(.danger, height: 40, size: 14))
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(Theme.text)
        .background(Theme.surface, in: .rect(cornerRadius: 24))
    }
}
