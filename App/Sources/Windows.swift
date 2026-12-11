import AppKit
import SwiftUI
import StrilloCore

/// A window without a frame that floats over the other apps.
final class Panel: NSPanel {
    /// For the rehearsal, which runs the app without disturbing whoever is using the Mac.
    static var areInvisible = false

    private let box = WindowBox()
    private var takesKeys = false
    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { false }
    // Without this, typing while a yell is up beeps at every key.
    override func keyDown(with event: NSEvent) {}

    init(level: NSWindow.Level, takesKeys: Bool = false) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = level
        self.takesKeys = takesKeys
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        if Self.areInvisible { alphaValue = 0 }
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    /// Shows a view, or updates the one it shows already so its animations carry on.
    @discardableResult func show(_ view: some View) -> PanelContent {
        let root = AnyView(view.environment(\.windowBox, box))
        if let content = contentView as? PanelContent {
            content.rootView = root
            return content
        }
        box.window = self
        let content = PanelContent(rootView: root)
        content.sizingOptions = [.intrinsicContentSize]
        contentView = content
        return content
    }
}

final class PanelContent: NSHostingView<AnyView> {
    var onClick: (() -> Void)?
    var onMove: ((NSRect) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        onClick != nil && frame.contains(point) ? self : super.hitTest(point)
    }

    /// Tells a click from a drag.
    override func mouseDown(with event: NSEvent) {
        guard let onClick, let window else { return super.mouseDown(with: event) }
        let start = NSEvent.mouseLocation, origin = window.frame.origin
        var moved = false
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), next.type == .leftMouseDragged {
            let mouse = NSEvent.mouseLocation
            moved = moved || hypot(mouse.x - start.x, mouse.y - start.y) > 5
            if moved { window.setFrameOrigin(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y)) }
        }
        if moved { onMove?(window.frame) } else { onClick() }
    }
}

/// Keeps the windows on the screen in step with the model.
final class Windows: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var panels: [String: Panel] = [:]
    /// Where each panel was last put. A panel only moves when this changes, so it stays where the user drags it.
    private var targets: [String: NSRect] = [:]
    private var moved: Task<Void, Never>?
    /// Where notes the user hasn't dragged were put, so they don't wander when others come and go.
    private var spots: [Note.ID: (urgency: Urgency, corner: CGPoint)] = [:]
    private var overlay: (screen: AppModel.Screen, panel: Panel)?
    private var yells: [Panel] = []
    private var yellScreens: [NSRect] = []
    private var hello: NSWindow?
    private var previousApp: NSRunningApplication?

    init(model: AppModel) {
        self.model = model
        super.init()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: nil, queue: .main) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { self?.userMoved(window) }
        }
        // A click in another app closes the list of waiting notes.
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            MainActor.assumeIsolated { if self?.model.isPileOpen == true { self?.model.isPileOpen = false } }
        }
        observe()
    }

    /// Remembers where the user dragged the doing note or the open pile, once they let go.
    private func userMoved(_ window: NSWindow?) {
        guard NSEvent.pressedMouseButtons & 1 == 1, let key = panels.first(where: { $0.value === window })?.key, ["doing", "pile"].contains(key) else { return }
        moved?.cancel()
        moved = Task {
            while NSEvent.pressedMouseButtons & 1 == 1 { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled, let frame = panels[key]?.frame else { return }
            if key == "pile" {
                model.pilePosition = CGPoint(x: frame.maxX, y: frame.minY)
            } else if let id = model.doing?.noteID, !model.isAsking {
                model.move(id, to: CGPoint(x: frame.minX, y: frame.maxY))
            }
        }
    }

    private func observe() {
        withObservationTracking { sync() } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private var mainFrame: NSRect { NSScreen.screens.first?.visibleFrame ?? .zero }
    private var screenWithMouse: NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens.first }

    private func sync() {
        syncHello()
        syncNotes()
        syncOverlay()
        syncYell()
    }

    // MARK: - Notes

    private func syncNotes() {
        var wanted: Set<String> = []
        let area = mainFrame.insetBy(dx: 20, dy: 20)

        func show(_ key: String, level: NSWindow.Level = .floating, _ view: some View, configure: (PanelContent) -> Void = { _ in }, frame: (NSSize) -> NSRect) {
            wanted.insert(key)
            let panel = panels[key] ?? Panel(level: level)
            let content = panel.show(view)
            configure(content)
            let target = frame(content.intrinsicContentSize)
            if targets[key] != target {
                panel.setFrame(target, display: true)
                targets[key] = target
            }
            panel.invalidateShadow()
            panels[key] = panel
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        func pile(_ size: NSSize) -> NSRect {
            let corner = model.pilePosition ?? CGPoint(x: area.maxX, y: area.minY)
            return keepOnScreen(NSRect(x: corner.x - size.width, y: corner.y, width: size.width, height: size.height))
        }

        if model.access == .denied, model.screen != .hello {
            show("no access", NoAccessView()) { NSRect(x: area.maxX - $0.width, y: area.maxY - $0.height, width: $0.width, height: $0.height) }
        } else if model.access == .granted, model.screen != .hello, !model.isOnCall {
            // The least urgent goes first, so the most urgent ends up in front.
            for note in model.imminent.reversed() {
                show(note.id, NoteView(note: note, now: model.now)) { content in
                    content.onClick = { [model] in model.screen = .open(note.id) }
                    content.onMove = { [model, weak self] frame in
                        self?.targets[note.id] = frame
                        model.move(note.id, to: CGPoint(x: frame.minX, y: frame.maxY))
                    }
                } frame: { place(note, $0) }
            }
            if let note = model.doingNote, let doing = model.doing {
                show("doing", DoingView(model: model, note: note, doing: doing)) { size in
                    if model.isAsking { return NSRect(x: mainFrame.midX - size.width / 2, y: mainFrame.midY - size.height / 2, width: size.width, height: size.height) }
                    return place(note, size)
                }
            }
            if model.isPileOpen {
                show("pile", PileView(model: model, maxHeight: mainFrame.height * 0.56), frame: pile)
            } else if !model.waiting.isEmpty || model.notes.isEmpty {
                show("face", PileFaceView(count: model.waiting.count)) { content in
                    content.onClick = { [model] in model.isPileOpen = true }
                    content.onMove = { [model, weak self] frame in
                        self?.targets["face"] = frame
                        model.pilePosition = CGPoint(x: frame.maxX, y: frame.minY)
                    }
                } frame: { pile($0) }
            }
        }
        if let toast = model.toast {
            show("toast", level: .statusBar, ToastView(model: model, toast: toast)) {
                NSRect(x: mainFrame.midX - $0.width / 2, y: mainFrame.minY + 22, width: $0.width, height: $0.height)
            }
        }
        for (key, panel) in panels where !wanted.contains(key) {
            panel.orderOut(nil)
            panels[key] = nil
            targets[key] = nil
        }
    }

    /// Moves a frame back inside the screen that its middle is on, or the nearest thing to it.
    private func keepOnScreen(_ frame: NSRect) -> NSRect {
        let middle = NSPoint(x: frame.midX, y: frame.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(middle) } ?? NSScreen.screens.first { $0.frame.intersects(frame) } ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame else { return frame }
        return NSRect(x: max(min(frame.minX, area.maxX - frame.width), area.minX), y: max(min(frame.minY, area.maxY - frame.height), area.minY), width: frame.width, height: frame.height)
    }

    /// Where a note goes: where the user left it, or the emptiest place near the middle for urgent notes and near the top right for the others.
    private func place(_ note: Note, _ size: NSSize) -> NSRect {
        let urgency = note.urgency(at: model.now)
        let spot = spots[note.id].flatMap { $0.urgency == urgency ? $0.corner : nil }
        if let corner = model.states[note.id]?.position ?? spot {
            return keepOnScreen(NSRect(x: corner.x, y: corner.y - size.height, width: size.width, height: size.height))
        }
        let area = mainFrame.insetBy(dx: 24, dy: 24)
        let goal = urgency == .urgent ? NSPoint(x: area.midX, y: area.midY + area.height * 0.15) : NSPoint(x: area.maxX, y: area.maxY)
        let others = panels.filter { $0.key != note.id && $0.key != "toast" && $0.key != "doing" }.map(\.value.frame)
        var best = NSRect(origin: area.origin, size: size), bestScore = CGFloat.infinity
        for x in stride(from: area.minX, through: max(area.minX, area.maxX - size.width), by: 30) {
            for y in stride(from: area.minY, through: max(area.minY, area.maxY - size.height), by: 30) {
                let spot = NSRect(x: x, y: y, width: size.width, height: size.height)
                let overlap = others.map { $0.insetBy(dx: -16, dy: -16).intersection(spot) }.map { $0.width * $0.height }.reduce(0, +)
                let score = overlap * 100 + hypot(spot.midX - goal.x, spot.midY - goal.y)
                if score < bestScore { (best, bestScore) = (spot, score) }
            }
        }
        spots[note.id] = (urgency, CGPoint(x: best.minX, y: best.maxY))
        return best
    }

    // MARK: - Editor and finished notes

    private func syncOverlay() {
        let wanted: AppModel.Screen? = [.none, .hello].contains(model.screen) ? nil : model.screen
        if let overlay, overlay.screen != wanted {
            overlay.panel.orderOut(nil)
            self.overlay = nil
            if wanted == nil { giveFocusBack() }
        }
        guard let wanted, overlay == nil, let screen = screenWithMouse else { return }
        let panel = Panel(level: .modalPanel, takesKeys: true)
        switch wanted {
        case .open(let id): panel.show(EditorView(model: model, note: model.note(id)))
        case .finished: panel.show(FinishedView(model: model))
        case .morning: panel.show(MorningView(model: model))
        default: panel.show(EditorView(model: model))
        }
        panel.hasShadow = false
        panel.setFrame(screen.frame, display: true)
        overlay = (wanted, panel)
        takeFocus(panel)
    }

    // MARK: - The yell

    private func syncYell() {
        let screens = NSScreen.screens.map(\.frame)
        guard let yell = model.yell else {
            if !yells.isEmpty {
                yells.forEach { $0.orderOut(nil) }
                yells = []
                if overlay == nil && hello == nil { giveFocusBack() }
            }
            return
        }
        if yells.isEmpty || yellScreens != screens {
            yells.forEach { $0.orderOut(nil) }
            yellScreens = screens
            yells = screens.map { frame in
                let panel = Panel(level: .screenSaver, takesKeys: true)
                panel.show(YellRoot(model: model, last: yell))
                panel.hasShadow = false
                panel.setFrame(frame, display: true)
                panel.orderFrontRegardless()
                return panel
            }
            let main = yells.first { $0.frame == screenWithMouse?.frame } ?? yells.first
            if let main { takeFocus(main) }
        }
    }

    // MARK: - First start

    private func syncHello() {
        guard model.screen == .hello else {
            hello?.delegate = nil
            hello?.close()
            hello = nil
            return
        }
        guard hello == nil else { return }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Strillo"
        window.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: HelloView(model: model))
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.delegate = self
        window.center()
        hello = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        hello = nil
        model.closeHello()
    }

    // MARK: - Focus

    /// Takes the keyboard, and remembers which app had it.
    private func takeFocus(_ panel: Panel) {
        if Panel.areInvisible { return panel.orderFrontRegardless() }
        let front = NSWorkspace.shared.frontmostApplication
        if front != .current { previousApp = front }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func giveFocusBack() {
        guard let app = previousApp else { return }
        previousApp = nil
        guard NSApp.isActive else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }
}

/// Follows the yell as it gets louder without rebuilding the window.
private struct YellRoot: View {
    var model: AppModel
    var last: AppModel.Yell

    var body: some View { YellView(model: model, yell: model.yell ?? last) }
}
