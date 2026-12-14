import AppKit

@main
struct Probe {
    static func main() throws {
        let args = CommandLine.arguments
        var settings = Settings(folders: Array(args.dropFirst(2)), address: "127.0.0.1", port: UInt16(args[1])!)
        precondition(settings.problem == nil && settings.graceMinutes == 10)
        var playback = Playback()
        playback.sent(peer: "tv", name: "movie", bytes: 256 * 1024, now: 1)
        precondition(playback.remaining(now: 1, minutes: 10) == 0)
        playback.sent(peer: "tv", name: "movie", bytes: 256 * 1024, now: 2)
        precondition(playback.remaining(now: 2, minutes: 10) == 600)
        precondition(playback.remaining(now: 62, minutes: 1) == 0)
        precondition(playback.remaining(now: 62, minutes: 2) == 60)
        precondition(playback.recentClients(now: 62).isEmpty)
        playback.sent(peer: "tv", name: "movie", bytes: 1024 * 1024, now: 70)
        precondition(playback.remaining(now: 129, minutes: 1) == 1)
        precondition(playback.remaining(now: 670, minutes: 10) == 0)

        let suite = "MoviesServerTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(try JSONEncoder().encode(settings), forKey: "settings")
        _ = NSApplication.shared
        let app = App(defaults: defaults)
        app.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        DispatchQueue.global().async {
            while let line = readLine() {
                DispatchQueue.main.sync {
                    switch line {
                    case "stop": app.stop()
                    case "start": app.start()
                    case "off", "on":
                        settings.preventSleep = line == "on"
                        app.apply(settings)
                    case "quit":
                        app.stop()
                        defaults.removePersistentDomain(forName: suite)
                        exit(0)
                    default:
                        if let minutes = Int(line) {
                            settings.graceMinutes = minutes
                            app.apply(settings)
                            let saved = try! JSONDecoder().decode(Settings.self, from: defaults.data(forKey: "settings")!)
                            precondition(saved == settings)
                        }
                    }
                    let menu = NSMenu()
                    app.menuNeedsUpdate(menu)
                    print(menu.items.map(\.title).joined(separator: " | "))
                    fflush(stdout)
                }
            }
            exit(0)
        }
        RunLoop.main.run()
    }
}
