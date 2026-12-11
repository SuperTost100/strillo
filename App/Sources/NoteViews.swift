import SwiftUI
import StrilloCore

/// A note on the desktop. The sooner it's due, the bigger and angrier it is.
struct NoteView: View {
    var note: Note
    var now: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wobble = false

    private struct Look {
        var width: CGFloat, radius: CGFloat, padding: CGFloat, face: CGFloat, font: CGFloat, weight: CGFloat, lines: CGFloat
    }

    private var look: Look {
        let long = note.title.count > 26
        switch note.urgency(at: now) {
        case .urgent: return Look(width: 470, radius: 46, padding: 32, face: 170, font: long ? 36 : 52, weight: 800, lines: 0.88)
        case .soon: return Look(width: 310, radius: 34, padding: 24, face: 104, font: long ? 25 : 31, weight: 750, lines: 0.9)
        default: return Look(width: 196, radius: 18, padding: 15, face: 0, font: 18, weight: 650, lines: 0.94)
        }
    }

    var body: some View {
        let look = look, urgency = note.urgency(at: now)
        VStack(alignment: .leading, spacing: 0) {
            if look.face > 0 {
                FaceView(mood: urgency == .urgent ? .angry : .annoyed)
                    .frame(width: look.face)
                    .rotationEffect(.degrees(wobble ? 2 : -2))
                    .padding(.bottom, 10)
            }
            Text(note.title)
                .font(Theme.brand(look.font, look.weight))
                .environment(\._lineHeightMultiple, look.lines)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            if let when = When.short(note, now) {
                Text(when).font(.system(size: 12, weight: .medium)).monospacedDigit().padding(.top, 6)
            }
        }
        .padding(look.padding)
        .frame(width: look.width, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background(urgency.color, in: .rect(cornerRadius: look.radius))
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .task(id: urgency) {
            wobble = false
            guard urgency == .urgent, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.4).repeatForever()) { wobble = true }
        }
    }
}

/// The sleeping note, closed: a small face with the number of notes that can wait.
struct PileFaceView: View {
    var count: Int

    var body: some View {
        HStack(spacing: 7) {
            FaceView(mood: .asleep, ink: Theme.quietText).frame(width: 26)
            if count > 0 { Text("\(count)").font(.system(size: 12, weight: .semibold)).monospacedDigit() }
        }
        .padding(EdgeInsets(top: 5, leading: 10, bottom: 7, trailing: 11))
        .foregroundStyle(Theme.quietText)
        .background(Theme.quiet, in: .capsule)
        .opacity(0.7)
        .contentShape(.capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? String(localized: "1 note can wait") : String(localized: "\(count) notes can wait"))
        .accessibilityAddTraits(.isButton)
    }
}

/// The sleeping note, open: the list of everything that can wait.
struct PileView: View {
    var model: AppModel
    var maxHeight: CGFloat
    @State private var hovered: Note.ID?

    var body: some View {
        let notes = model.waiting
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                FaceView(mood: .asleep, ink: Theme.quietText).frame(width: 34)
                Text(notes.isEmpty ? String(localized: "Nothing to do") : model.doingNote != nil ? String(localized: "After this one") : String(localized: "\(notes.count) can wait")).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { model.isPileOpen = false } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 28, height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.quietMuted)
                .accessibilityLabel("Close")
            }
            .padding(EdgeInsets(top: 0, leading: 8, bottom: 6, trailing: 0))
            .contentShape(.rect)
            .gesture(WindowDragGesture())
            if notes.isEmpty {
                Button("Add a note") { model.add() }.buttonStyle(.pill(.primary, height: 36, size: 14)).padding(8)
            } else if CGFloat(notes.count) * 44 > maxHeight {
                ScrollView { rows(notes) }.frame(height: maxHeight)
            } else {
                rows(notes)
            }
        }
        .padding(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
        .frame(width: 236, alignment: .leading)
        .foregroundStyle(Theme.quietText)
        .background(Theme.quiet, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line))
        .onExitCommand { model.isPileOpen = false }
    }

    private func rows(_ notes: [Note]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(notes) { note in
                Button {
                    model.isPileOpen = false
                    model.screen = .open(note.id)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(note.title).font(.system(size: 13.5, weight: .medium)).multilineTextAlignment(.leading)
                        if let when = When.short(note, model.now) {
                            Text(when).font(.system(size: 11.5)).foregroundStyle(Theme.quietMuted)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(hovered == note.id ? Color.gray.opacity(0.14) : .clear, in: .rect(cornerRadius: 8))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? note.id : hovered == note.id ? nil : hovered }
            }
        }
    }
}

/// The note being done now, with its timer.
struct DoingView: View {
    var model: AppModel
    var note: Note
    var doing: AppModel.Doing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLeaving = false

    var body: some View {
        let asking = model.isAsking
        VStack(alignment: .leading, spacing: 0) {
            FaceView(mood: .happy).frame(width: asking ? 130 : 96).padding(.bottom, 10)
            Text(asking ? String(localized: "Is it finished?") : note.title)
                .font(Theme.brand(asking ? 38 : 28, 750))
                .environment(\._lineHeightMultiple, 0.9)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            if asking {
                Text("You've been on \"\(note.title)\" for \(Int(model.now.timeIntervalSince(doing.startedAt) / 60)) minutes.")
                    .font(.system(size: 15))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: 8, leading: 0, bottom: 18, trailing: 0))
                HStack(spacing: 10) {
                    Button("Finished", action: leave).buttonStyle(.pill(.ink))
                    Button("Still on it") { model.keepDoing() }.buttonStyle(.pill(.outline))
                }
            } else {
                TimelineView(.periodic(from: doing.startedAt, by: 1)) { context in
                    let seconds = max(0, Int(context.date.timeIntervalSince(doing.startedAt)))
                    Text(String(format: seconds < 3600 ? "%2$d:%3$02d" : "%1$d:%2$02d:%3$02d", seconds / 3600, seconds / 60 % 60, seconds % 60))
                        .font(.system(size: 40, weight: .bold))
                        .monospacedDigit()
                }
                .padding(EdgeInsets(top: 6, leading: 0, bottom: 2, trailing: 0))
                Text("Asks if you've finished at \(Int((doing.askAt.timeIntervalSince(doing.startedAt) / 60).rounded())):00")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.bottom, 16)
                HStack(spacing: 10) {
                    Button("Finished", action: leave).buttonStyle(.pill(.ink))
                    Button("Stop") { model.stopDoing() }.buttonStyle(.pill())
                }
            }
        }
        .padding(24)
        .frame(width: asking ? 460 : 300, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background { RoundedRectangle(cornerRadius: 34).fill(Theme.green).gesture(WindowDragGesture()) }
        .environment(\.colorScheme, .light)
        .scaleEffect(isLeaving ? 0.2 : 1)
        .opacity(isLeaving ? 0 : 1)
    }

    /// The note shrinks away, then counts as finished.
    private func leave() {
        guard !reduceMotion else { return model.finish(note) }
        withAnimation(Theme.ease) { isLeaving = true } completion: { model.finish(note) }
    }
}

struct NoAccessView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FaceView(mood: .annoyed).frame(width: 84)
            Text("Strillo can't see your notes").font(Theme.brand(22, 750))
            Text("It needs access to Reminders, where your notes are saved. Turn it on in System Settings, under Privacy & Security.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Open System Settings") { openReminderSettings() }.buttonStyle(.pill(.ink))
        }
        .font(.system(size: 14))
        .padding(22)
        .frame(width: 350, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background(Theme.amber, in: .rect(cornerRadius: 24))
        .environment(\.colorScheme, .light)
    }
}

func openReminderSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
}

struct ToastView: View {
    var model: AppModel
    var toast: AppModel.Toast

    var body: some View {
        HStack(spacing: 10) {
            Text(toast.text).font(.system(size: 15, weight: .medium)).lineLimit(2).padding(.trailing, 10)
            if toast.undo != nil {
                Button("Undo") { model.undo() }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(.white.opacity(0.14), in: .rect(cornerRadius: 9))
            }
        }
        .padding(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 8))
        .frame(minHeight: 48)
        .foregroundStyle(.white)
        .background(Color(hex: 0x141414), in: .rect(cornerRadius: 14))
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }
}
