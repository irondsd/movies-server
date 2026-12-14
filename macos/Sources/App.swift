import AppKit
import SwiftUI

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let hold = SleepHold()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private var settings = Settings()
    private var window: NSWindow?
    private var server: HTTPServer?
    private var generation = UUID()
    private var playback = Playback()
    private var ready = false
    private var error: String?
    private var timer: Timer?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = Mark.menuIcon()
        status.button?.toolTip = "Movies Server"
        let menu = NSMenu()
        menu.delegate = self
        menuNeedsUpdate(menu)
        status.menu = menu
        if let data = defaults.data(forKey: "settings"),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = saved
            start()
        } else { showSettings() }
    }

    func applicationWillTerminate(_ notification: Notification) { stop() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    @objc func start() {
        guard server == nil else { return }
        error = settings.problem
        if error != nil { showSettings(); return }
        let token = generation
        do {
            let instance = try HTTPServer(settings: settings) { [weak self] event in
                DispatchQueue.main.async {
                    guard let self, self.generation == token else { return }
                    switch event {
                    case .ready:
                        self.ready = true
                        self.status.button?.toolTip = "Movies Server • \(self.settings.url)"
                    case .failure(let message):
                        self.stop()
                        self.error = message
                        self.showSettings()
                    case let .sent(peer, name, bytes):
                        self.playback.sent(peer: peer, name: name, bytes: bytes, now: self.now)
                        self.updateHold()
                    }
                }
            }
            server = instance
            instance.start()
        } catch {
            self.error = error.localizedDescription
            showSettings()
        }
    }

    @objc func stop() {
        generation = UUID()
        server?.stop()
        server = nil
        ready = false
        timer?.invalidate()
        timer = nil
        playback = Playback()
        hold.set(false)
        status.button?.toolTip = "Movies Server • Stopped"
    }

    private var secondsLeft: TimeInterval {
        playback.remaining(now: now, minutes: settings.graceMinutes)
    }

    private func updateHold() {
        let needed = settings.preventSleep && secondsLeft > 0
        hold.set(needed)
        if !needed {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            let check = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.updateHold() }
            RunLoop.main.add(check, forMode: .common)
            timer = check
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func row(_ title: String, _ symbol: String? = nil, _ action: Selector? = nil, _ key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        }
        row(ready ? "Server Running" : (server == nil ? "Server Stopped" : "Starting…"),
            ready ? "checkmark.circle.fill" : "stop.circle")
        if ready {
            row(settings.url, "doc.on.doc", #selector(copyAddress))
            menu.items.last?.toolTip = "Copy server address"
            let clients = playback.recentClients(now: now)
            if let active = clients.first {
                let title = active.name.count > 45 ? String(active.name.prefix(42)) + "…" : active.name
                row("Streaming \(title)", "play.fill")
                menu.items.last?.toolTip = active.name
            }
            row("Recent video clients: \(clients.count)", "tv")
            if hold.active {
                let remaining = Int(ceil(secondsLeft / 60))
                row(clients.isEmpty ? "Keeping Mac awake · \(remaining) min left" : "Keeping Mac awake", "cup.and.saucer.fill")
            } else if settings.preventSleep && secondsLeft > 0 {
                row("Couldn’t prevent sleep", "exclamationmark.triangle")
            } else {
                row(settings.preventSleep ? "Normal sleep" : "Sleep prevention off", "moon")
            }
        }
        menu.addItem(.separator())
        if settings.folders.count == 1 {
            row("Open Movies Folder", "folder", #selector(openFolder))
            menu.items.last?.representedObject = settings.folders.first
        } else {
            row("Open Shared Folder", "folder")
            let folders = NSMenu()
            for path in settings.folders {
                let item = folders.addItem(withTitle: URL(fileURLWithPath: path).lastPathComponent,
                                           action: #selector(openFolder), keyEquivalent: "")
                item.target = self
                item.representedObject = path
            }
            menu.items.last?.submenu = folders
        }
        if server == nil { row("Start Server", "play.circle", #selector(start)) }
        else { row("Stop Server", "stop.circle", #selector(stop)) }
        row("Settings…", "gearshape", #selector(showSettings), ",")
        menu.addItem(.separator())
        row("Quit Movies Server", nil, #selector(quit), "q")
    }

    @objc private func copyAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(settings.url, forType: .string)
    }

    @objc private func openFolder(_ sender: NSMenuItem) {
        if let path = sender.representedObject as? String { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func apply(_ draft: Settings) {
        let restart = settings.folders != draft.folders || settings.address != draft.address
            || settings.port != draft.port
        settings = draft
        defaults.set(try? JSONEncoder().encode(draft), forKey: "settings")
        if restart { stop() }
        if server == nil { start() }
        else { updateHold() }
    }

    @objc private func showSettings() {
        if window?.isVisible != true {
            let view = SettingsView(draft: settings, port: String(settings.port),
                                    grace: String(settings.graceMinutes), running: server != nil,
                                    error: error, save: { [weak self] draft in
                guard let self else { return }
                self.window?.close()
                self.apply(draft)
            }, cancel: { [weak self] in self?.window?.close() })
            let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.styleMask = [.titled, .closable]
            panel.title = "Movies Server Settings"
            panel.isReleasedWhenClosed = false
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
