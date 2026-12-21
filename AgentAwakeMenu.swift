import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let flagDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/AgentAwake")
    private var flag: URL { flagDir.appendingPathComponent("enabled") }
    private var hoursFile: URL { flagDir.appendingPathComponent("hours") }
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let scheduleLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let startMenu = NSMenu()
    private let stopMenu = NSMenu()
    private let allDay = NSMenuItem(title: "All day", action: #selector(setAllDay), keyEquivalent: "")
    private let toggle = NSMenuItem(title: "Keep awake with lid closed", action: #selector(toggleEnabled), keyEquivalent: "")
    private let othersLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let wakeLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var timer: Timer?
    private var shownSymbol = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        othersLine.isEnabled = false
        menu.addItem(othersLine)
        scheduleLine.isEnabled = false
        menu.addItem(scheduleLine)
        wakeLine.isEnabled = false
        menu.addItem(wakeLine)
        menu.addItem(.separator())
        for hour in 0...23 {
            startMenu.addItem(hourItem(hour, action: #selector(setStart(_:))))
        }
        for hour in 1...24 {
            stopMenu.addItem(hourItem(hour, action: #selector(setStop(_:))))
        }
        let start = NSMenuItem(title: "Start at", action: nil, keyEquivalent: "")
        start.submenu = startMenu
        menu.addItem(start)
        let stop = NSMenuItem(title: "Stop at", action: nil, keyEquivalent: "")
        stop.submenu = stopMenu
        menu.addItem(stop)
        allDay.target = self
        menu.addItem(allDay)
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

    private func hourItem(_ hour: Int, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: Self.label(hour), action: action, keyEquivalent: "")
        item.tag = hour
        item.target = self
        return item
    }

    private static func label(_ hour: Int) -> String {
        hour == 24 ? "Midnight" : String(format: "%02d:00", hour)
    }

    // Same defaults as the helper when the file is missing or invalid.
    private func hours() -> (start: Int, end: Int) {
        let text = (try? String(contentsOf: hoursFile, encoding: .utf8)) ?? ""
        let parts = text.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard parts.count == 2, (0...23).contains(parts[0]), (1...24).contains(parts[1]) else { return (6, 23) }
        return (parts[0], parts[1])
    }

    private func saveHours(start: Int, end: Int) {
        do {
            try FileManager.default.createDirectory(at: flagDir, withIntermediateDirectories: true)
            try "\(start) \(end)\n".write(to: hoursFile, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.refresh() }
    }

    @objc private func setStart(_ sender: NSMenuItem) { saveHours(start: sender.tag, end: hours().end) }
    @objc private func setStop(_ sender: NSMenuItem) { saveHours(start: hours().start, end: sender.tag) }
    @objc private func setAllDay() { saveHours(start: 0, end: 24) }

    private func pmset(_ args: String...) -> [Substring] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n")
    }

    private func sleepDisabled() -> Bool {
        pmset("-g").contains { line in
            let parts = line.split(whereSeparator: \.isWhitespace)
            return parts.first == "SleepDisabled" && parts.last == "1"
        }
    }

    /// Other processes that hold a sleep assertion, so the menu can say why the Mac stays on.
    private func otherBlockers() -> [String] {
        let types: Set<Substring> = ["PreventSystemSleep", "PreventUserIdleSystemSleep", "DenySystemSleep"]
        var counts: [String: Int] = [:]
        for line in pmset("-g", "assertions") {
            guard let open = line.firstIndex(of: "("), let close = line.firstIndex(of: ")"), open < close,
                  line.trimmingCharacters(in: .whitespaces).hasPrefix("pid ") else { continue }
            let words = line.split(whereSeparator: \.isWhitespace)
            guard let type = words.first(where: { types.contains($0) }) else { continue }
            var name = String(line[line.index(after: open)..<close])
            if name == "powerd" { continue }
            if type == "DenySystemSleep" || name == "configd", let q = line.split(separator: "\"").dropFirst().first {
                name = q.contains("InternetSharing") ? "Internet Sharing" : String(q)
            }
            counts[name, default: 0] += 1
        }
        return counts.keys.sorted().map { counts[$0]! > 1 ? "\($0) ×\(counts[$0]!)" : $0 }
    }

    private func dailyWake() -> String? {
        let lines = pmset("-g", "sched")
        guard let i = lines.firstIndex(where: { $0.hasPrefix("Repeating power events") }), i + 1 < lines.count,
              lines[i + 1].hasPrefix(" ") else { return nil }
        return lines[i + 1].trimmingCharacters(in: .whitespaces)
    }

    private func refresh() {
        let enabled = isEnabled
        let helperInstalled = FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/local.agent-awake.plist")
        let symbol: String
        let text: String
        if !helperInstalled {
            symbol = "exclamationmark.triangle"
            text = "Helper not installed"
        } else if !enabled {
            symbol = "moon.zzz"
            text = sleepDisabled() ? "Off: turning off…" : "Off: normal sleep"
        } else if sleepDisabled() {
            symbol = "cup.and.saucer.fill"
            text = "On: awake, lid can close"
        } else {
            symbol = "cup.and.saucer"
            text = "On: standby, outside hours or on battery"
        }
        toggle.state = enabled ? .on : .off
        let (start, end) = hours()
        let isAllDay = start == end || (start == 0 && end == 24)
        scheduleLine.title = isAllDay
            ? "Schedule: all day, on power only"
            : "Schedule: \(Self.label(start))–\(Self.label(end)), on power only"
        allDay.state = isAllDay ? .on : .off
        startMenu.items.forEach { $0.state = !isAllDay && $0.tag == start ? .on : .off }
        stopMenu.items.forEach { $0.state = !isAllDay && $0.tag == end ? .on : .off }
        let others = otherBlockers()
        othersLine.title = others.isEmpty
            ? "No other app keeps the Mac awake"
            : "Also kept awake by: \(others.joined(separator: ", "))"
        wakeLine.title = dailyWake().map { "Scheduled wake: \($0)" } ?? "Scheduled wake: none"
        // A new image while the menu opens resizes the status item and crashed AppKit layout.
        if symbol != shownSymbol {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)
            image?.isTemplate = true
            item.button?.image = image
            shownSymbol = symbol
        }
        let tip = "Agent Awake: \(text)" + (others.isEmpty ? "" : "\nAlso awake: \(others.joined(separator: ", "))")
        if item.button?.toolTip != tip { item.button?.toolTip = tip }
        statusLine.title = text
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
