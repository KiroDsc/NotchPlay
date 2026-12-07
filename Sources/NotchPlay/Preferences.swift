import Foundation
import AppKit
import SwiftUI
import UserNotifications

// MARK: - Raccourcis apps de l'Accueil (persistés dans UserDefaults)

final class AppShortcuts: ObservableObject {
    static let shared = AppShortcuts()
    @Published var bundleIDs: [String] = [] { didSet { save() } }
    private let key = "notchplay.shortcuts"

    init() {
        bundleIDs = UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    private func save() {
        UserDefaults.standard.set(bundleIDs, forKey: key)
    }

    func add(_ bid: String) {
        guard !bundleIDs.contains(bid) else { return }
        bundleIDs.append(bid)
    }

    func remove(_ bid: String) {
        bundleIDs.removeAll { $0 == bid }
    }

    func move(from source: IndexSet, to destination: Int) {
        bundleIDs.move(fromOffsets: source, toOffset: destination)
    }

    /// Ouvre un NSOpenPanel pour choisir une app.
    func pickAndAdd() {
        let panel = NSOpenPanel()
        panel.title = "Choisis une app à ajouter"
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK,
           let url = panel.url,
           let bundle = Bundle(url: url),
           let bid = bundle.bundleIdentifier {
            add(bid)
        }
    }

    func info(for bid: String) -> (name: String, icon: NSImage)? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        let name = url.deletingPathExtension().lastPathComponent
        return (name, icon)
    }

    func launch(_ bid: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in }
    }
}

// MARK: - Minuteur

final class CountdownTimer: ObservableObject {
    static let shared = CountdownTimer()

    struct State {
        let total: TimeInterval
        var remaining: TimeInterval
        var running: Bool
    }

    @Published var state: State?
    private var tick: Timer?
    private let notifID = "notchplay.timer"

    func start(seconds: TimeInterval) {
        tick?.invalidate()
        state = State(total: seconds, remaining: seconds, running: true)
        scheduleTick()
        scheduleSystemNotification(after: seconds)
        tryTriggerShortcut(minutes: Int(seconds / 60))
    }

    func togglePause() {
        guard var s = state else { return }
        s.running.toggle()
        state = s
        if s.running { scheduleTick() } else { tick?.invalidate() }
    }

    func reset() {
        tick?.invalidate(); tick = nil
        state = nil
        cancelSystemNotification()
        tryTriggerStopShortcut()
    }

    private func scheduleTick() {
        tick = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, var s = self.state, s.running else { return }
            s.remaining = max(0, s.remaining - 1)
            self.state = s
            if s.remaining == 0 { self.fireAlarm() }
        }
    }

    private func fireAlarm() {
        tick?.invalidate(); tick = nil
        // bip système × 3
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 * Double(i)) {
                if let s = NSSound(named: NSSound.Name("Glass")) {
                    s.play()
                } else {
                    NSSound.beep()
                }
            }
        }
    }

    var progress: Double {
        guard let s = state, s.total > 0 else { return 0 }
        return 1.0 - (s.remaining / s.total)
    }

    var isFinished: Bool {
        if let s = state, s.remaining == 0 { return true }
        return false
    }

    // MARK: - Intégration système

    /// Programme une vraie notification macOS pour quand le timer finit.
    /// *S'intègre au Centre de notifications comme un vrai minuteur système.*
    private func scheduleSystemNotification(after seconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = "Minuteur terminé"
        content.body = formatBody(seconds: seconds)
        content.sound = .default
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1),
                                                        repeats: false)
        let req = UNNotificationRequest(identifier: notifID, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    private func cancelSystemNotification() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notifID])
    }

    private func formatBody(seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        if m >= 1 { return "Le minuteur de \(m) minute\(m > 1 ? "s" : "") est terminé." }
        return "Le minuteur est terminé."
    }

    /// Essaie d'appeler un Raccourci utilisateur nommé "NotchPlay Timer" avec
    /// le nombre de minutes en entrée. Si le Raccourci existe et contient l'action
    /// "Démarrer minuteur" (Horloge), un vrai minuteur est créé dans Horloge.app.
    /// Si pas de Raccourci → silencieux, rien ne se passe.
    private func tryTriggerShortcut(minutes: Int) {
        guard minutes > 0,
              let url = URL(string: "shortcuts://run-shortcut?name=NotchPlay%20Timer&input=text&text=\(minutes)")
        else { return }
        runShortcut(url: url)
    }

    /// Appelle "NotchPlay Timer Stop" qui contient l'action "Terminer le minuteur"
    /// → kill le minuteur Horloge en cours.
    private func tryTriggerStopShortcut() {
        guard let url = URL(string: "shortcuts://run-shortcut?name=NotchPlay%20Timer%20Stop")
        else { return }
        runShortcut(url: url)
    }

    private func runShortcut(url: URL) {
        NSWorkspace.shared.open(url, configuration: {
            let c = NSWorkspace.OpenConfiguration()
            c.activates = false
            c.addsToRecentItems = false
            return c
        }())
    }
}
