import Cocoa

final class NotchWindow: NSWindow {
    init(screen: NSScreen) {
        let notchSize = NotchWindow.notchSize(for: screen)
        let frame = NotchWindow.topCenteredFrame(size: notchSize, on: screen)

        // designated initializer de NSWindow — SANS screen:
        super.init(contentRect: frame,
                   styleMask: [.borderless],
                   backing: .buffered,
                   defer: false)

        // positionne sur le bon écran après l'init
        setFrame(frame, display: false)

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        // niveau juste au-dessus de la barre de menu → on dessine PAR-DESSUS la notch
        self.level = .init(Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        self.ignoresMouseEvents = false
        self.isMovable = false
    }

    /// Taille EXACTE de la notch physique. Pilule invisible au repos.
    /// Visible uniquement quand le contenu déborde (timer à gauche, panneau étendu en hover/pinned).
    static func notchSize(for screen: NSScreen) -> NSSize {
        if #available(macOS 12.0, *),
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let notchW = screen.frame.width - left.width - right.width
            // auxiliaryTopLeftArea.height = hauteur du menu bar sur écran à notch = hauteur réelle de la notch
            let notchH = left.height
            return NSSize(width: notchW, height: notchH)
        }
        // fallback pour les écrans sans aux areas (rare)
        let notchH = screen.safeAreaInsets.top
        let w: CGFloat = screen.frame.width >= 3024 ? 220 : 200
        return NSSize(width: w, height: max(notchH, 32))
    }

    /// `size` est la taille TOTALE de la fenêtre (overshoot inclus, voir NotchView.topOvershoot).
    /// On shift le y pour que les `overshoot` pixels du haut dépassent le haut de l'écran (invisibles),
    /// ce qui élimine la fine ligne qui apparaissait entre le haut de la pilule et le vrai haut de l'écran.
    static func topCenteredFrame(size: NSSize, on screen: NSScreen, hOffset: CGFloat = 0) -> NSRect {
        let overshoot: CGFloat = NotchView.topOvershoot
        let x = screen.frame.midX - size.width / 2 + hOffset
        let y = screen.frame.maxY - size.height + overshoot
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    // la fenêtre fait la taille du conteneur SwiftUI → s'étend avec lui
    func resize(to size: NSSize, hOffset: CGFloat = 0, animated: Bool) {
        guard let screen else { return }
        let new = NotchWindow.topCenteredFrame(size: size, on: screen, hOffset: hOffset)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().setFrame(new, display: true)
            }
        } else {
            setFrame(new, display: true)
        }
    }

    override var canBecomeKey: Bool { true }
}
