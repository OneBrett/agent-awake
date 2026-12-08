import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let flagDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/AgentAwake")
    private var flag: URL { flagDir.appendingPathComponent("enabled") }
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let toggle = NSMenuItem(title: "Keep awake with lid closed", action: #selector(toggleEnabled), keyEquivalent: "")
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        let schedule = NSMenuItem(title: "Schedule: 06:00–23:00, on power only", action: nil, keyEquivalent: "")
        schedule.isEnabled = false
        menu.addItem(schedule)
        menu.addItem(.separator())
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Agent Awake", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu

        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
            MainActor.assumeIsolated { self.refresh() }
        }
    }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    private var isEnabled: Bool { FileManager.default.fileExists(atPath: flag.path) }

    @objc private func toggleEnabled() {
        do {
            if isEnabled {
                try FileManager.default.removeItem(at: flag)
            } else {
                try FileManager.default.createDirectory(at: flagDir, withIntermediateDirectories: true)
                try Data().write(to: flag)
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
        // The daemon reacts to the flag change within a few seconds.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.refresh() }
    }

    private func sleepDisabled() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g"]
        let pipe = Pipe()
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return false }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").contains { line in
            let parts = line.split(whereSeparator: \.isWhitespace)
            return parts.first == "SleepDisabled" && parts.last == "1"
        }
    }

    private func refresh() {
        let enabled = isEnabled
        let helperInstalled = FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/local.agent-awake.plist")
        let symbol: String
        let text: String
        if !helperInstalled {
            symbol = "exclamationmark.triangle"
            text = "Helper not installed"
        } else if sleepDisabled() {
            symbol = "cup.and.saucer.fill"
            text = enabled ? "Awake: lid can close" : "Turning off…"
        } else if enabled {
            symbol = "cup.and.saucer"
            text = "Standby: outside hours or on battery"
        } else {
            symbol = "moon.zzz"
            text = "Off: normal sleep"
        }
        toggle.state = enabled ? .on : .off
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = "Agent Awake: \(text)"
        statusLine.title = text
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
