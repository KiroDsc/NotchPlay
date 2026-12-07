import Cocoa
import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [NotchWindow] = []
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ n: Notification) {
        buildStatusItem()
        rebuild()

        // Permission pour les notifications système (minuteur)
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]) { _, _ in }
        UNUserNotificationCenter.current().delegate = NotificationForegroundDelegate.shared
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.rebuild() }
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "music.note",
                                           accessibilityDescription: "NotchPlay")
        statusItem.button?.image?.isTemplate = true
        let menu = NSMenu()
        menu.addItem(withTitle: "À propos", action: #selector(about), keyEquivalent: "")
            .target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter NotchPlay",
                     action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func about() {
        let a = NSAlert()
        a.messageText = "NotchPlay"
        a.informativeText = """
        Widget musical qui s'étend autour de la notch.
        Scrub · Volume · Like Spotify (Cmd+S) · Visualiseur · Paroles synchronisées (LRCLIB).

        Hover la notch pour l'ouvrir.
        """
        a.runModal()
    }

    // Fait apparaître la notification en popup même quand NotchPlay est actif (LSUIElement)
    final class NotificationForegroundDelegate: NSObject, UNUserNotificationCenterDelegate {
        static let shared = NotificationForegroundDelegate()
        func userNotificationCenter(_ center: UNUserNotificationCenter,
                                    willPresent notification: UNNotification,
                                    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            completionHandler([.banner, .sound])
        }
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }; windows.removeAll()
        for screen in NSScreen.screens {
            guard screen.safeAreaInsets.top > 0 else { continue } // écrans à notch seulement
            let win = NotchWindow(screen: screen)
            let collapsed = NotchWindow.notchSize(for: screen)
            let host = NSHostingView(rootView:
                NotchView(collapsedSize: collapsed) { [weak win] size, hOffset in
                    win?.resize(to: size, hOffset: hOffset, animated: true)
                })
            host.frame = win.contentView!.bounds
            host.autoresizingMask = [.width, .height]
            win.contentView = host
            win.orderFrontRegardless()
            windows.append(win)
        }
    }
}
