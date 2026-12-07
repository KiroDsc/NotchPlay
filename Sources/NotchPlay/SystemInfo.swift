import Foundation
import AppKit
import IOKit.ps
import IOKit.pwr_mgt

// MARK: - Battery

enum Battery {
    static func percent() -> Int? {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef],
              let ps = list.first,
              let dict = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
              let current = dict[kIOPSCurrentCapacityKey] as? Int,
              let maxCap = dict[kIOPSMaxCapacityKey] as? Int, maxCap > 0 else { return nil }
        return Int((Double(current) / Double(maxCap)) * 100)
    }

    static func isCharging() -> Bool {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef],
              let ps = list.first,
              let dict = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any] else { return false }
        return (dict[kIOPSIsChargingKey] as? Bool) ?? false
    }
}

// MARK: - Caffeine (keep display awake)

final class Caffeine: ObservableObject {
    static let shared = Caffeine()
    @Published private(set) var active = false
    private var assertionID: IOPMAssertionID = 0

    func toggle() {
        if active { stop() } else { start() }
    }

    func start() {
        let reason = "NotchPlay — Keep display awake" as CFString
        let r = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason, &assertionID
        )
        if r == kIOReturnSuccess { active = true }
    }

    func stop() {
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        active = false
    }
}

// MARK: - Clipboard history

final class ClipboardMonitor: ObservableObject {
    static let shared = ClipboardMonitor()
    @Published var items: [String] = []
    private var lastChange: Int = -1
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        lastChange = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        guard let s = pb.string(forType: .string), !s.isEmpty else { return }
        if items.first == s { return }
        items.insert(s, at: 0)
        if items.count > 12 { items.removeLast() }
    }

    func copyBack(_ s: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
        lastChange = pb.changeCount
    }
}
