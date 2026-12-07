import Foundation
import AppKit
import Combine
import CoreLocation
import EventKit

// MARK: - Weather (Open-Meteo, API gratuite sans clé)

final class WeatherService: ObservableObject {
    static let shared = WeatherService()
    @Published var tempC: Double?
    @Published var code: Int?       // weather code Open-Meteo
    @Published var city: String?
    private var timer: Timer?

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        // geoloc par IP (ip-api.com — free, pas de clé)
        guard let url = URL(string: "https://ip-api.com/json/?fields=status,city,lat,lon") else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let lat = json["lat"] as? Double,
                  let lon = json["lon"] as? Double else { return }
            DispatchQueue.main.async { self?.city = json["city"] as? String }
            self?.fetchWeather(lat: lat, lon: lon)
        }.resume()
    }

    private func fetchWeather(lat: Double, lon: Double) {
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code")!
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = json["current"] as? [String: Any],
                  let t = cur["temperature_2m"] as? Double else { return }
            DispatchQueue.main.async {
                self?.tempC = t
                self?.code = cur["weather_code"] as? Int
            }
        }.resume()
    }

    /// SF Symbol d'après le weather code Open-Meteo
    func symbol() -> String {
        guard let c = code else { return "cloud.fill" }
        switch c {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82: return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
}

// MARK: - CPU / RAM / net

final class SystemMonitor: ObservableObject {
    static let shared = SystemMonitor()
    @Published var cpuPercent: Double = 0
    @Published var ramPercent: Double = 0
    @Published var ramUsedGB: Double = 0
    @Published var ramTotalGB: Double = 0

    private var timer: Timer?
    private var lastCpuTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) = (0, 0, 0, 0)

    func start() {
        guard timer == nil else { return }
        _ = sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.sample()
        }
    }

    func stop() { timer?.invalidate(); timer = nil }

    @discardableResult
    private func sample() -> Bool {
        sampleCPU()
        sampleRAM()
        return true
    }

    private func sampleCPU() {
        var size = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        var cpuInfo = host_cpu_load_info()
        let r = withUnsafeMutablePointer(to: &cpuInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(mach_host_self(), Int32(HOST_CPU_LOAD_INFO), $0, &size)
            }
        }
        guard r == KERN_SUCCESS else { return }

        let user   = cpuInfo.cpu_ticks.0
        let system = cpuInfo.cpu_ticks.1
        let idle   = cpuInfo.cpu_ticks.2
        let nice   = cpuInfo.cpu_ticks.3

        let dUser   = user - lastCpuTicks.user
        let dSystem = system - lastCpuTicks.system
        let dIdle   = idle - lastCpuTicks.idle
        let dNice   = nice - lastCpuTicks.nice
        let total   = dUser + dSystem + dIdle + dNice

        if total > 0 {
            let active = Double(dUser + dSystem + dNice)
            DispatchQueue.main.async {
                self.cpuPercent = active / Double(total) * 100.0
            }
        }
        lastCpuTicks = (user, system, idle, nice)
    }

    private func sampleRAM() {
        var vmStat = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let r = withUnsafeMutablePointer(to: &vmStat) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), Int32(HOST_VM_INFO64), $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return }

        let pageSize = UInt64(vm_kernel_page_size)
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        let activeBytes = UInt64(vmStat.active_count) * pageSize
        let wiredBytes  = UInt64(vmStat.wire_count) * pageSize
        let compBytes   = UInt64(vmStat.compressor_page_count) * pageSize
        let used = activeBytes + wiredBytes + compBytes

        DispatchQueue.main.async {
            self.ramTotalGB = Double(totalBytes) / 1_073_741_824.0
            self.ramUsedGB  = Double(used) / 1_073_741_824.0
            self.ramPercent = Double(used) / Double(totalBytes) * 100.0
        }
    }
}

// MARK: - Bluetooth devices battery

struct BTDevice: Identifiable {
    let id = UUID()
    let name: String
    let batteryPct: Int?
    let symbol: String
}

final class BluetoothBattery: ObservableObject {
    static let shared = BluetoothBattery()
    @Published var devices: [BTDevice] = []
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let d = Self.query()
            DispatchQueue.main.async { self?.devices = d }
        }
    }

    /// Parse `system_profiler SPBluetoothDataType -json`
    private static func query() -> [BTDevice] {
        let task = Process()
        task.launchPath = "/usr/sbin/system_profiler"
        task.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do { try task.run() } catch { return [] }
        task.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sp = json["SPBluetoothDataType"] as? [[String: Any]],
              let first = sp.first,
              let connected = first["device_connected"] as? [[String: Any]]
        else { return [] }

        var devs: [BTDevice] = []
        for entry in connected {
            for (name, info) in entry {
                guard let dict = info as? [String: Any] else { continue }
                let battery = (dict["device_batteryLevelMain"] as? String)
                    ?? (dict["device_batteryLevelLeft"] as? String)
                let pct = battery.flatMap { Int($0.replacingOccurrences(of: "%", with: "")) }
                let lname = name.lowercased()
                let sym: String
                if lname.contains("airpod") || lname.contains("beats") || lname.contains("headphone") {
                    sym = "airpodspro"
                } else if lname.contains("mouse") {
                    sym = "magicmouse"
                } else if lname.contains("keyboard") {
                    sym = "keyboard.fill"
                } else if lname.contains("trackpad") {
                    sym = "rectangle.on.rectangle"
                } else {
                    sym = "antenna.radiowaves.left.and.right"
                }
                devs.append(BTDevice(name: name, batteryPct: pct, symbol: sym))
            }
        }
        return devs.sorted { ($0.batteryPct ?? 999) < ($1.batteryPct ?? 999) }
    }
}

// MARK: - Calendar — prochain event

final class CalendarWatcher: ObservableObject {
    static let shared = CalendarWatcher()
    @Published var nextEvent: EKEvent?
    private let store = EKEventStore()
    private var timer: Timer?

    func start() {
        requestAccess { [weak self] granted in
            guard granted else { return }
            self?.refresh()
            self?.timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
                self?.refresh()
            }
        }
    }

    private func requestAccess(_ completion: @escaping (Bool) -> Void) {
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { ok, _ in DispatchQueue.main.async { completion(ok) } }
        } else {
            store.requestAccess(to: .event) { ok, _ in DispatchQueue.main.async { completion(ok) } }
        }
    }

    func refresh() {
        let now = Date()
        let soon = now.addingTimeInterval(12 * 3600)
        let predicate = store.predicateForEvents(withStart: now, end: soon, calendars: nil)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.startDate >= now }
            .sorted { $0.startDate < $1.startDate }
        DispatchQueue.main.async { self.nextEvent = events.first }
    }
}

// MARK: - Global hotkey (⌃⌥N)

final class HotkeyManager {
    static let shared = HotkeyManager()
    private var monitor: Any?
    private var localMonitor: Any?
    var onTrigger: (() -> Void)?

    func install() {
        uninstall()
        let handler: (NSEvent) -> Void = { [weak self] e in
            // ⌃⌥N : flags contient control + option, et key code 45 = N
            let required: NSEvent.ModifierFlags = [.control, .option]
            if e.modifierFlags.intersection(.deviceIndependentFlagsMask) == required,
               e.keyCode == 45 {
                self?.onTrigger?()
            }
        }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { handler($0) }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in handler(e); return e }
    }

    func uninstall() {
        [monitor, localMonitor].compactMap { $0 }.forEach { NSEvent.removeMonitor($0) }
        monitor = nil; localMonitor = nil
    }
}

// MARK: - Pomodoro cycles (focus 25 / pause 5)

final class Pomodoro: ObservableObject {
    static let shared = Pomodoro()

    enum Phase { case focus, break_, idle }

    @Published var phase: Phase = .idle
    @Published var remaining: TimeInterval = 0
    @Published var completedToday: Int = 0

    private var tick: Timer?
    private let focusDuration: TimeInterval = 25 * 60
    private let breakDuration: TimeInterval = 5 * 60
    private let keyToday = "notchplay.pomo.today"
    private let keyDate  = "notchplay.pomo.date"

    init() { loadToday() }

    func startFocus() {
        phase = .focus
        remaining = focusDuration
        scheduleTick()
    }

    func stop() {
        tick?.invalidate(); tick = nil
        phase = .idle
        remaining = 0
    }

    private func scheduleTick() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.remaining = max(0, self.remaining - 1)
            if self.remaining == 0 { self.cyclePhase() }
        }
    }

    private func cyclePhase() {
        NSSound(named: "Glass")?.play()
        switch phase {
        case .focus:
            completedToday += 1
            saveToday()
            phase = .break_
            remaining = breakDuration
        case .break_:
            phase = .focus
            remaining = focusDuration
        case .idle:
            break
        }
    }

    private func saveToday() {
        UserDefaults.standard.set(completedToday, forKey: keyToday)
        UserDefaults.standard.set(Calendar.current.startOfDay(for: Date()), forKey: keyDate)
    }

    private func loadToday() {
        if let d = UserDefaults.standard.object(forKey: keyDate) as? Date,
           Calendar.current.isDateInToday(d) {
            completedToday = UserDefaults.standard.integer(forKey: keyToday)
        }
    }

    var progress: Double {
        let total = phase == .focus ? focusDuration : breakDuration
        guard total > 0 else { return 0 }
        return 1.0 - (remaining / total)
    }
}

// MARK: - Network throughput (upload/download en KB/s)

final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()
    @Published var uploadKBps: Double = 0
    @Published var downloadKBps: Double = 0
    private var lastSample: (in: UInt64, out: UInt64, ts: Date)?
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        _ = sample()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.sample()
        }
    }

    func stop() { timer?.invalidate(); timer = nil }

    @discardableResult
    private func sample() -> Bool {
        let (bin, bout) = readBytes()
        let now = Date()
        if let last = lastSample {
            let dt = now.timeIntervalSince(last.ts)
            guard dt > 0 else { return false }
            let dIn = bin >= last.in ? bin - last.in : 0
            let dOut = bout >= last.out ? bout - last.out : 0
            DispatchQueue.main.async {
                self.downloadKBps = Double(dIn) / dt / 1024
                self.uploadKBps = Double(dOut) / dt / 1024
            }
        }
        lastSample = (bin, bout, now)
        return true
    }

    /// Lit bytes in/out via `netstat -ib` (interface principale non-loopback).
    private func readBytes() -> (UInt64, UInt64) {
        let t = Process()
        t.launchPath = "/usr/sbin/netstat"
        t.arguments = ["-ibn"]
        let pipe = Pipe(); t.standardOutput = pipe; t.standardError = Pipe()
        do { try t.run() } catch { return (0, 0) }
        t.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        var totIn: UInt64 = 0, totOut: UInt64 = 0
        var seen: Set<String> = []
        for line in out.split(separator: "\n").dropFirst() {
            let cols = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard cols.count > 9,
                  !cols[0].hasPrefix("lo"),      // skip loopback
                  !cols[0].hasPrefix("gif"),
                  !cols[0].hasPrefix("stf"),
                  !cols[0].hasPrefix("utun"),
                  !seen.contains(cols[0]) else { continue }
            seen.insert(cols[0])
            if let bin = UInt64(cols[6]), let bout = UInt64(cols[9]) {
                totIn += bin; totOut += bout
            }
        }
        return (totIn, totOut)
    }
}

// MARK: - Battery health + temps estimé

enum BatteryHealth {
    struct Info {
        var percent: Int
        var isCharging: Bool
        var healthPercent: Int?       // % de la capacité design restante
        var timeToEmptyMin: Int?      // minutes restantes avant 0% (si débranché)
        var timeToFullMin: Int?       // minutes restantes avant 100% (si en charge)
    }

    static func fetch() -> Info {
        var info = Info(percent: Battery.percent() ?? 0, isCharging: Battery.isCharging())

        // ioreg pour la santé et les estimations
        let t = Process()
        t.launchPath = "/usr/sbin/ioreg"
        t.arguments = ["-rc", "AppleSmartBattery"]
        let pipe = Pipe(); t.standardOutput = pipe; t.standardError = Pipe()
        do { try t.run() } catch { return info }
        t.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        var design: Int?, nominal: Int?
        for line in out.split(separator: "\n") {
            let l = String(line)
            if l.contains("\"DesignCapacity\" ="),
               let v = extractInt(l) { design = v }
            if l.contains("\"AppleRawMaxCapacity\" =") || l.contains("\"MaxCapacity\" ="),
               let v = extractInt(l), nominal == nil { nominal = v }
            if l.contains("\"AvgTimeToEmpty\" ="),
               let v = extractInt(l), v > 0, v < 1000 { info.timeToEmptyMin = v }
            if l.contains("\"AvgTimeToFull\" ="),
               let v = extractInt(l), v > 0, v < 1000 { info.timeToFullMin = v }
        }
        if let d = design, let n = nominal, d > 0 {
            info.healthPercent = Int((Double(n) / Double(d)) * 100)
        }
        return info
    }

    private static func extractInt(_ s: String) -> Int? {
        guard let r = s.range(of: #"\d+"#, options: .regularExpression) else { return nil }
        return Int(s[r])
    }
}

// MARK: - Screenshot

enum ScreenshotTool {
    static func interactive() {
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = ["-i", "-c"]  // interactive selection → clipboard
        try? task.run()
    }

    static func fullScreen() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let path = home.appendingPathComponent("Desktop/notchplay-\(Int(Date().timeIntervalSince1970)).png").path
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        task.arguments = [path]
        try? task.run()
    }
}
