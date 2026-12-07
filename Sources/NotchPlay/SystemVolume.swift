import Foundation

// *contrôle du volume système via AppleScript — zéro permission, marche partout*
enum SystemVolume {

    static func get() -> Double {
        run("output volume of (get volume settings)").flatMap(Double.init).map { $0 / 100.0 } ?? 0.5
    }

    static func set(_ v: Double) {
        let pct = Int(max(0, min(1, v)) * 100)
        _ = run("set volume output volume \(pct)")
    }

    static func isMuted() -> Bool {
        run("output muted of (get volume settings)") == "true"
    }

    static func setMuted(_ muted: Bool) {
        _ = run("set volume \(muted ? "with" : "without") output muted")
    }

    @discardableResult
    private static func run(_ source: String) -> String? {
        var err: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let out = script.executeAndReturnError(&err)
        if err != nil { return nil }
        return out.stringValue
    }
}
