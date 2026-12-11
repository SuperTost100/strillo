#if DEBUG
import AppKit
import SwiftUI
import StrilloCore

/// Draws every screen to a PNG without showing a window, for checking the look: `Strillo --snapshot <folder>`.
enum Snapshots {
    static func take(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let defaults = UserDefaults(suiteName: "one.tost.strillo.snapshots")!
        defaults.removePersistentDomain(forName: "one.tost.strillo.snapshots")
        let model = AppModel(store: MemoryStore(MemoryStore.demo), defaults: defaults)
        model.voice.isMuted = true
        let loaded = Task { await model.reload() }
        while model.notes.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        _ = loaded
        let notes = MemoryStore.demo, club = notes[0]
        let doing = AppModel.Doing(noteID: club.id, startedAt: Date().addingTimeInterval(-1478), askAt: Date().addingTimeInterval(22))
        func yell(_ level: Int, _ title: String? = nil, picking: Bool = false) -> AppModel.Yell {
            var note = club
            if let title { note.title = title }
            return AppModel.Yell(note: note, level: level, lastSpoke: Date(), handledBefore: Date(), isPickingTime: picking)
        }
        let wide = NSSize(width: 1920, height: 1080), small = NSSize(width: 1280, height: 720)

        for dark in [false, true] {
            func shot(_ name: String, _ view: some View, size: NSSize? = nil) {
                draw(AnyView(view), size, dark).map { try? $0.write(to: folder.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")) }
            }
            shot("note-urgent", NoteView(note: club, now: model.now))
            shot("note-urgent-long", NoteView(note: yell(1, "Mandare il video a Luca prima della riunione").note, now: model.now))
            shot("note-soon", NoteView(note: notes[1], now: model.now))
            shot("note-today", NoteView(note: notes[2], now: model.now))
            shot("pile", PileView(model: model, maxHeight: 600))
            shot("doing", DoingView(model: model, note: club, doing: doing))
            shot("pile-face", PileFaceView(count: 4))
            shot("no-access", NoAccessView())
            shot("toast", ToastView(model: model, toast: .init(text: "Finished: Write to the club", undo: {})))
            shot("add", EditorView(model: model), size: small)
            shot("open", EditorView(model: model, note: model.note(club.id)), size: small)
            shot("hello", HelloView(model: model))
            shot("finished", FinishedView(model: model), size: small)
            shot("settings", SettingsView(model: model))
            shot("morning", MorningView(model: model), size: small)
            if !dark {
                shot("yell-1", YellView(model: model, yell: yell(1)), size: wide)
                shot("yell-3-long", YellView(model: model, yell: yell(3, "Consegnare la relazione di chimica")), size: small)
                shot("yell-later", YellView(model: model, yell: yell(2, picking: true)), size: wide)
            }
        }
    }

    /// Runs the demo with invisible windows and prints what's on the screen after every step: `Strillo --rehearse`.
    static func rehearse(_ model: AppModel) async {
        func step(_ name: String, _ action: () async -> Void) async {
            await action()
            try? await Task.sleep(for: .milliseconds(700))
            print("\n\(name): yell \(model.yell.map { "\($0.note.title) \($0.level)" } ?? "-"), doing \(model.doingNote?.title ?? "-")\(model.isAsking ? " asking" : ""), screen \(model.screen), toast \(model.toast?.text ?? "-"), notes \(model.notes.count), finished \(model.finished.count), untimed \(model.untimed.map(\.title))")
            for window in NSApp.windows where window.isVisible && window is Panel {
                let f = window.frame
                print("  level \(window.level.rawValue)  \(Int(f.width))x\(Int(f.height)) at \(Int(f.minX)),\(Int(f.minY))")
            }
        }
        func find(_ title: String) -> Note { model.notes.first { $0.title.hasPrefix(title) }! }
        func click(_ text: String) async {
            let process = Process()
            process.executableURL = Bundle.main.executableURL
            process.arguments = ["--press", "\(getpid())", text]
            await withCheckedContinuation { done in
                process.terminationHandler = { @Sendable _ in done.resume() }
                do { try process.run() } catch { done.resume() }
            }
            let found = process.terminationStatus == 0
            if !found { print("  NOT FOUND: \(text)") }
        }
        func type(_ text: String) {
            func field(_ view: NSView) -> NSView? { (view as? NSTextField)?.isEditable == true ? view : view.subviews.lazy.compactMap(field).first }
            guard let window = NSApp.windows.last(where: { $0.isVisible && $0.contentView.flatMap(field) != nil }), let found = window.contentView.flatMap(field) else { return print("  NO FIELD") }
            if !(window.firstResponder is NSTextView) { window.makeFirstResponder(found) }
            guard let editor = window.firstResponder as? NSTextView else { return print("  NO EDITOR") }
            editor.insertText(text.replacingOccurrences(of: "\n", with: ""), replacementRange: NSRange(location: NSNotFound, length: 0))
            if text.hasSuffix("\n") { editor.doCommand(by: #selector(NSResponder.insertNewline)) }
        }
        let later = Date().addingTimeInterval(11 * 60)
        await step("Start") {}
        // A real call on this Mac, or the night, would hold the question back.
        await step("The first unlock of the day") {
            model.preferences.waitsDuringCalls = false
            model.preferences.quietTo = model.preferences.quietFrom
            model.askAboutUntimed()
        }
        await step("Pick a time") { await click("Pick a time") }
        await step("In 1 hour") { await click("In 1 hour") }
        await step("Just a note") { await click("Just a note") }
        await step("Close") { await click("Close") }
        await step("It asks once a day") { model.askAboutUntimed() }
        await step("Ten minutes later, if it isn't night") { model.tick(at: later) }
        await step("A yell begins") { model.begin(find("Write")) }
        await step("Later") { await click("Later") }
        await step("In 1 hour") { await click("In 1 hour") }
        await step("Do it now from a yell") { model.begin(find("Write")); }
        await step("pressed") { await click("Do it now") }
        await step("25 minutes later") { model.tick(at: Date().addingTimeInterval(26 * 60)) }
        await step("Finished") { await click("Finished") }
        await step("Undo") { await click("Undo") }
        await step("Add") { model.add() }
        await step("Save with nothing typed") { await click("Save note") }
        await step("Cancel") { await click("Cancel") }
        await step("Add again") { model.add() }
        await step("Type a sentence") { type("scrivere a Luca tra 20 minuti, importante") }
        await step("Press Return") { type("\n") }
        await step("Later, by saying when") { model.begin(find("Scrivere a Luca")) }
        await step("Later") { await click("Later") }
        await step("a time it can't read") { type("boh\n") }
        await step("tra due ore, as a number") { type("tra 2 ore\n") }
        await step("Open a note, then delete it") { model.screen = .open(find("Answer").id) }
        await step("deleted") { await click("Delete") }
        await step("Undo") { await click("Undo") }
        await step("Test yell, then the emergency exit") { model.testYell(); model.emergencyExit() }
        await step("Yell at a finished note") { model.begin(find("Scrivere a Luca")); model.finish(find("Scrivere a Luca")) }
        await step("Finished notes") { model.screen = .finished }
        await step("Put back") { await click("Put back") }
        await step("Open the sleeping note") { model.screen = .none; model.isPileOpen = true }
        await step("Drag it") { model.pilePosition = CGPoint(x: 400, y: 900) }
        await step("Open a note from it") { await click("Change the light bulb") }
        await step("Close it") { await click("Close") }
        await step("Everything done") { model.screen = .none; model.notes.forEach(model.finish) }
    }

    /// Downloads the sergeant if needed, then makes yells without playing them: `Strillo --yells <folder> <title>...`.
    static func yells(into folder: URL, _ titles: [String]) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let voice = Voice()
        let watcher = Task {
            while !Task.isCancelled {
                print(voice.sergeant.state)
                try? await Task.sleep(for: .seconds(10))
            }
        }
        try await voice.sergeant.download()
        watcher.cancel()
        print("state", voice.sergeant.state)
        let start = Date()
        voice.sergeant.prepare(titles)
        for (n, title) in titles.enumerated() {
            for level in 1...3 {
                while voice.sergeant.recording(title, level: level) == nil, Date().timeIntervalSince(start) < 300 { try await Task.sleep(for: .milliseconds(200)) }
                guard let file = voice.sergeant.recording(title, level: level) else { print("FAILED", title, level); continue }
                print(String(format: "%.1f s", Date().timeIntervalSince(start)), title, level)
                try? FileManager.default.copyItem(at: file, to: folder.appending(path: "\(n)-\(level).wav"))
            }
            let language = Voice.language(of: title)
            let file = await withCheckedContinuation { done in voice.distort(Voice.line(title, level: 1, language: language), language: language) { done.resume(returning: $0) } }
            try? FileManager.default.copyItem(at: file, to: folder.appending(path: "\(n)-distorted.wav"))
        }
    }

    /// Presses a button of another app, the way VoiceOver does.
    static func press(_ element: AXUIElement, _ text: String) -> Bool {
        func value(_ name: String) -> CFTypeRef? {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
        }
        if value(kAXRoleAttribute) as? String == kAXButtonRole, [value(kAXTitleAttribute), value(kAXDescriptionAttribute)].contains(where: { ($0 as? String).map { $0 == text || $0.hasPrefix(text + ",") } ?? false }) {
            return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
        }
        return (value(kAXChildrenAttribute) as? [AXUIElement] ?? []).contains { press($0, text) }
    }

    private static func draw(_ view: AnyView, _ size: NSSize?, _ dark: Bool) -> Data? {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size ?? host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
#endif
