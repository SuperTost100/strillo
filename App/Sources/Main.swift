import AppKit
import Carbon.HIToolbox
import StrilloCore

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--make-yells") {
            Task {
                do { try await Sergeant.makeYells(); exit(0) } catch { exit(1) }
            }
            dispatchMain()
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var model: AppModel!
    private var windows: Windows!
    private var statusItem: NSStatusItem!
    private var hotKeys: [HotKey] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        var isDemo = arguments.contains("--demo")
        #if DEBUG
        if let i = arguments.firstIndex(of: "--snapshot"), i + 1 < arguments.count {
            Snapshots.take(into: URL(fileURLWithPath: arguments[i + 1]))
            return NSApp.terminate(nil)
        }
        if let i = arguments.firstIndex(of: "--press"), i + 2 < arguments.count, let pid = pid_t(arguments[i + 1]) {
            exit(Snapshots.press(AXUIElementCreateApplication(pid), arguments[i + 2]) ? 0 : 1)
        }
        if let i = arguments.firstIndex(of: "--yells"), i + 2 < arguments.count {
            Task {
                do { try await Snapshots.yells(into: URL(fileURLWithPath: arguments[i + 1]), Array(arguments[(i + 2)...])) } catch { print(error) }
                NSApp.terminate(nil)
            }
            return
        }
        let isRehearsal = arguments.contains("--rehearse")
        if isRehearsal {
            isDemo = true
            Panel.areInvisible = true
        }
        #else
        let isRehearsal = false
        #endif

        let defaults = isDemo ? UserDefaults(suiteName: "one.tost.strillo.demo")! : .standard
        if isDemo {
            defaults.removePersistentDomain(forName: "one.tost.strillo.demo")
            defaults.set(true, forKey: "saidHello")
        }
        model = AppModel(store: isDemo ? MemoryStore(MemoryStore.demo) : RemindersStore(), defaults: defaults)
        model.voice.isMuted = isRehearsal || arguments.contains("--mute")

        NSApp.mainMenu = mainMenu()
        Pointer.shared.start()
        model.start()
        windows = Windows(model: model)
        #if DEBUG
        if isRehearsal {
            Task {
                await Snapshots.rehearse(model)
                NSApp.terminate(nil)
            }
            return
        }
        #endif

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = .menuBarFace
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.setAccessibilityLabel("Strillo")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        observe()

        hotKeys = [
            HotKey(kVK_ANSI_N, controlKey | optionKey) { [model] in model?.add() },
            HotKey(kVK_Escape, controlKey | optionKey | cmdKey) { [model] in model?.emergencyExit() },
        ]
    }

    func applicationWillTerminate(_ notification: Notification) { model?.voice.sergeant.stop() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.add()
        return false
    }

    private func observe() {
        withObservationTracking {
            let urgent = model.notes.filter { $0.urgency(at: model.now) >= .soon }.count
            let label = urgent == 0 ? "" : model.isOnCall ? " \(urgent) waiting" : " \(urgent) urgent"
            if statusItem.button?.title != label { statusItem.button?.title = label }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    // MARK: - Menus

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let add = menu.addItem(withTitle: "Add a note", action: #selector(addNote), keyEquivalent: "n")
        add.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(withTitle: "Finished notes", action: #selector(showFinished), keyEquivalent: "")
        menu.addItem(.separator())
        switch model.voice.sergeant.state {
        case .missing where Sergeant.canRun: menu.addItem(withTitle: "Get the sergeant's voice (2 GB)", action: #selector(getSergeant), keyEquivalent: "")
        case .downloading(let done): menu.addItem(withTitle: "Getting the sergeant's voice, \(Int(done * 100))%", action: nil, keyEquivalent: "")
        default: break
        }
        menu.addItem(withTitle: "Yell at me", action: #selector(testYell), keyEquivalent: "")
        menu.addItem(.separator())
        let info = Bundle.main.infoDictionary ?? [:]
        let version = (info["CFBundleShortVersionString"] as? String ?? "").replacingOccurrences(of: "-", with: " ")
        menu.addItem(withTitle: "Strillo \(version) (\(info["StrilloCommit"] as? String ?? ""))", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Quit Strillo", action: #selector(NSApplication.terminate), keyEquivalent: "")
        for item in menu.items where item.action != nil && item.action != #selector(NSApplication.terminate) { item.target = self }
    }

    @objc private func addNote() { model.add() }
    @objc private func testYell() { model.testYell() }
    @objc private func getSergeant() { Task { await model.getSergeant() } }
    @objc private func showFinished() { model.screen = model.access == .granted ? .finished : .hello }

    /// Strillo has no menu bar of its own, but pasting only works when an Edit menu exists.
    private func mainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let menu = NSMenu()
        for submenu in [NSMenu(title: "Strillo"), edit] { menu.addItem(withTitle: submenu.title, action: nil, keyEquivalent: "").submenu = submenu }
        return menu
    }
}

/// A keyboard shortcut that works in every app.
final class HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var isListening = false

    init(_ key: Int, _ modifiers: Int, _ action: @escaping () -> Void) {
        let id = UInt32(Self.actions.count + 1)
        Self.actions[id] = action
        Self.listen()
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(key), UInt32(modifiers), EventHotKeyID(signature: 0x5354_524c, id: id), GetApplicationEventTarget(), 0, &ref)
    }

    private static func listen() {
        guard !isListening else { return }
        isListening = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = id.id
            MainActor.assumeIsolated { HotKey.actions[pressed]?() }
            return noErr
        }, 1, &type, nil, nil)
    }
}
