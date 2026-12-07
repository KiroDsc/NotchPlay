import SwiftUI
import Combine
import AppKit

// MARK: - Store

final class PlayerStore: ObservableObject {
    static let shared = PlayerStore()
    @Published var now: NowPlaying?
    @Published var playing = false
    @Published var liked = false
    @Published var volume: Double = 0.5
    @Published var lyrics: [LyricsFetcher.SyncedLine] = []
    @Published var plainLyrics: String?

    private var timer: Timer?
    private var pollTimer: Timer?
    private var tokens: [NSObjectProtocol] = []
    private var lastLyricsKey: String = ""
    private var didBootstrap = false

    init() {}
    deinit { tokens.forEach(DistributedNotificationCenter.default().removeObserver) }

    func bootstrapIfNeeded() {
        guard !didBootstrap else { return }
        didBootstrap = true

        let nc = DistributedNotificationCenter.default()
        for name in [MediaRemote.infoDidChange, MediaRemote.playingDidChange] {
            tokens.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let n = self.now, self.playing else { return }
            self.now?.elapsed = min(n.elapsed + 1, n.duration)
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        DispatchQueue.main.async { [weak self] in
            self?.refresh()
            self?.loadVolume()
        }
    }

    func refresh() {
        NowPlayingBridge.fetch { [weak self] n in
            guard let self else { return }
            let changed = self.now?.title != n?.title || self.now?.artist != n?.artist
            self.now = n
            if changed, let n { self.fetchLyricsIfNeeded(for: n) }
        }
        NowPlayingBridge.isPlaying { [weak self] p in self?.playing = p }
    }

    func loadVolume() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let v = SystemVolume.get()
            DispatchQueue.main.async { self?.volume = v }
        }
    }

    func toggle()   { NowPlayingBridge.togglePlayPause(); refreshSoon() }
    func next()     { NowPlayingBridge.next(); refreshSoon() }
    func previous() { NowPlayingBridge.previous(); refreshSoon() }
    func seek(to t: Double) { NowPlayingBridge.seek(to: t); now?.elapsed = t }
    func setVolume(_ v: Double) {
        volume = v
        DispatchQueue.global(qos: .userInitiated).async { SystemVolume.set(v) }
    }
    func toggleLike() {
        DispatchQueue.global(qos: .userInitiated).async { SpotifyControl.toggleLike() }
        liked.toggle()
    }

    private func fetchLyricsIfNeeded(for n: NowPlaying) {
        let key = "\(n.artist)|\(n.title)|\(Int(n.duration))"
        guard key != lastLyricsKey else { return }
        lastLyricsKey = key
        lyrics = []; plainLyrics = nil
        LyricsFetcher.fetch(artist: n.artist, title: n.title, album: n.album,
                            duration: n.duration) { [weak self] res in
            DispatchQueue.main.async {
                self?.lyrics = res?.synced ?? []
                self?.plainLyrics = res?.plain
            }
        }
    }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refresh() }
    }
}

// MARK: - View

enum ExpandedTab: Hashable { case player, lyrics }

struct NotchView: View {
    /// Pixels de dépassement au-dessus du haut de l'écran.
    /// Invisibles (clippés par le bord haut) mais éliminent la ligne fine
    /// entre la pilule et le haut du notch physique.
    static let topOvershoot: CGFloat = 2

    // *Tous les stores sont des singletons.*
    // *Raison : AppDelegate.rebuild() recrée les NSHostingView quand macOS envoie*
    // *didChangeScreenParameters (ouverture/fermeture d'app plein écran, etc.).*
    // *Avec @StateObject, chaque reconstruction repartait à zéro → bug timer qui disparaît.*
    @ObservedObject var store = PlayerStore.shared
    @ObservedObject private var caffeine = Caffeine.shared
    @ObservedObject private var clipboard = ClipboardMonitor.shared
    @ObservedObject private var shortcuts = AppShortcuts.shared
    @ObservedObject private var countdown = CountdownTimer.shared
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var bluetooth = BluetoothBattery.shared
    @ObservedObject private var sysmon = SystemMonitor.shared
    @ObservedObject private var cal = CalendarWatcher.shared

    @State private var hover = false
    @State private var pinned = false
    @State private var section: PinnedSection = .music
    @State private var tab: ExpandedTab = .player
    @State private var scrubbing: Double? = nil
    @State private var collapseTask: DispatchWorkItem?
    @State private var outsideClickMonitor: Any?

    let collapsedSize: CGSize
    let onSizeChange: (CGSize, CGFloat) -> Void

    private var isOpen: Bool { hover || pinned }
    private var expandedSize: CGSize {
        if pinned { return CGSize(width: 820, height: 320) }
        return CGSize(width: 440, height: tab == .lyrics ? 240 : 180)
    }

    /// Extensions latérales : le contenu détermine combien la pilule déborde.
    /// - Timer actif → +46 à gauche (ring timer visible)
    /// - Musique active → +46 à gauche (cover visible) + 40 à droite (barres visibles)
    private var collapsedExtras: (left: CGFloat, right: CGFloat) {
        var left: CGFloat = 0
        var right: CGFloat = 0
        if countdown.state != nil { left += 46 }
        if store.now != nil { left += 46; right += 40 }
        return (left, right)
    }

    private var collapsedDynamicSize: CGSize {
        let e = collapsedExtras
        return CGSize(width: collapsedSize.width + e.left + e.right,
                      height: collapsedSize.height)
    }
    private var currentSize: CGSize { isOpen ? expandedSize : collapsedDynamicSize }

    /// Shift horizontal pour que l'extension soit asymétrique :
    /// hOffset = (rightExtra - leftExtra) / 2 → bord gauche à midX - W/2 - leftExtra,
    /// bord droit à midX + W/2 + rightExtra.
    private var currentHOffset: CGFloat {
        if isOpen { return 0 }
        let e = collapsedExtras
        return (e.right - e.left) / 2
    }

    private var progressRatio: Double {
        guard let n = store.now, n.duration > 0 else { return 0 }
        return (scrubbing ?? n.elapsed) / n.duration
    }

    var body: some View {
        ZStack(alignment: .top) {
            // La forme remplit toute la frame (y compris les 2px d'overshoot invisibles au-dessus)
            NotchShape(cornerRadius: isOpen ? 22 : collapsedSize.height / 2.4)
                .fill(Color.black)
                .shadow(color: .black.opacity(0.55), radius: isOpen ? 28 : 0, y: isOpen ? 10 : 0)

            // Tap handler + contenu — padded de topOvershoot pour rester dans la zone visible
            Group {
                if !pinned {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.48, dampingFraction: 0.78)) {
                                pinned = true
                            }
                            store.refresh(); store.loadVolume(); clipboard.start()
                        }
                }

                Group {
                    if pinned {
                        pinnedContent
                            .padding(.horizontal, 14).padding(.top, collapsedSize.height + 6).padding(.bottom, 12)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.96, anchor: .top)
                                    .combined(with: .opacity)
                                    .combined(with: .offset(y: -10)),
                                removal: .opacity.combined(with: .offset(y: -6))
                            ))
                    } else if hover {
                        hoveredContent
                            .padding(.horizontal, 14).padding(.top, collapsedSize.height + 8).padding(.bottom, 12)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.95, anchor: .top)
                                    .combined(with: .opacity)
                                    .combined(with: .offset(y: -6)),
                                removal: .opacity
                            ))
                    } else {
                        collapsedContent
                            .padding(.horizontal, 10).frame(height: collapsedSize.height)
                            .transition(.opacity)
                    }
                }
            }
            .padding(.top, Self.topOvershoot)   // pousse le contenu sous la bordure invisible
        }
        .frame(width: currentSize.width, height: currentSize.height + Self.topOvershoot)
        .contentShape(Rectangle())
        .animation(.spring(response: 0.48, dampingFraction: 0.82), value: hover)
        .animation(.spring(response: 0.48, dampingFraction: 0.82), value: pinned)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: tab)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: section)
        .onHover { h in
            collapseTask?.cancel()
            if h {
                hover = true
                store.refresh(); store.loadVolume()
            } else if !pinned {
                let t = DispatchWorkItem { hover = false }
                collapseTask = t
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: t)
            } else { hover = false }
        }
        .onChange(of: currentSize) { s in
            onSizeChange(CGSize(width: s.width, height: s.height + Self.topOvershoot), currentHOffset)
        }
        .onChange(of: currentHOffset) { _ in
            onSizeChange(CGSize(width: currentSize.width, height: currentSize.height + Self.topOvershoot), currentHOffset)
        }
        .onChange(of: pinned) { isPinned in
            // Click en dehors du notch = ferme le mode pinned.
            // Global monitor ne voit QUE les events hors de notre app → parfait.
            if isPinned {
                outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                    matching: [.leftMouseDown, .rightMouseDown]
                ) { _ in
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                        pinned = false
                        hover = false
                    }
                }
            } else {
                if let m = outsideClickMonitor {
                    NSEvent.removeMonitor(m)
                    outsideClickMonitor = nil
                }
            }
        }
        .onAppear {
            store.bootstrapIfNeeded()
            weather.start()
            bluetooth.start()
            cal.start()
            clipboard.start()
            NetworkMonitor.shared.start()
            HotkeyManager.shared.onTrigger = {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                    pinned.toggle()
                    if pinned { store.refresh(); store.loadVolume() }
                }
            }
            HotkeyManager.shared.install()
            // scroll sur la pilule → ajuste le volume
            NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
                if hover && !pinned {
                    let newVol = max(0, min(1, store.volume + Double(e.scrollingDeltaY) * 0.01))
                    store.setVolume(newVol)
                }
                return e
            }
            onSizeChange(CGSize(width: currentSize.width, height: currentSize.height + Self.topOvershoot), currentHOffset)
        }
        .onDisappear {
            if let m = outsideClickMonitor {
                NSEvent.removeMonitor(m)
                outsideClickMonitor = nil
            }
        }
    }

    // MARK: Collapsed
    private var collapsedContent: some View {
        HStack(spacing: 6) {
            // Timer à gauche si actif — persiste même si on quitte la section Horloge
            if let s = countdown.state {
                TimerRing(remaining: s.remaining, total: s.total,
                          size: collapsedSize.height - 4, color: .orange)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.4).combined(with: .opacity),
                        removal: .scale(scale: 0.4).combined(with: .opacity)))
            }
            // Cover de la musique si lecture active (décalée de 10px à gauche pour sortir plus de la notch)
            if store.now != nil {
                CoverWithRing(image: store.now?.artwork,
                              progress: progressRatio,
                              size: collapsedSize.height - 4,
                              color: .white)
                    .offset(x: -5)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            Spacer(minLength: 4)
            AudioBars(elapsed: store.now?.elapsed ?? 0,
                      playing: store.playing, color: .white)
        }
        .padding(.horizontal, 4)
        .frame(height: collapsedSize.height)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: countdown.state != nil)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: store.now != nil)
    }

    // MARK: Hovered (mode intermédiaire : onglets simples lecteur/paroles)
    @ViewBuilder
    private var hoveredContent: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                hoveredTab("Lecteur", .player, "play.rectangle.fill")
                hoveredTab("Paroles", .lyrics, "quote.bubble.fill")
                Spacer()
                HStack(spacing: 3) {
                    Image(systemName: "hand.tap.fill").font(.system(size: 8))
                    Text("Clic n'importe où pour agrandir")
                }
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.35))
            }
            if let n = store.now {
                switch tab {
                case .player: musicPlayerPanel(n, compact: true)
                case .lyrics: lyricsPanel(elapsed: n.elapsed)
                }
            } else { emptyPlaceholder }
        }
    }

    private func hoveredTab(_ label: String, _ t: ExpandedTab, _ symbol: String) -> some View {
        Button { tab = t } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10))
                Text(label).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(tab == t ? .white : .white.opacity(0.4))
        }
        .buttonStyle(.plain)
    }

    // MARK: Pinned (grand format Notchy — chrome du haut + section active)
    @ViewBuilder
    private var pinnedContent: some View {
        VStack(spacing: 10) {
            TopChrome(section: $section, caffeine: caffeine, store: store,
                      onClose: { pinned = false; hover = false })

            // zone principale : section à gauche, paroles à droite (sauf si la section est music, elle prend toute la largeur avec paroles intégrées à droite)
            HStack(alignment: .top, spacing: 14) {
                sectionContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if section != .music {
                    Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Lecteur").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                        miniPlayerRight
                    }
                    .frame(width: 220)
                }
            }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        ZStack {
            switch section {
            case .music:     musicSection
            case .clock:     ClockSection(timer: countdown)
            case .notes:     TasksSection()
            case .clipboard: ClipboardSection(monitor: clipboard)
            case .system:    SystemSection()
            case .devtools:  DevtoolsSection()
            case .settings:  SettingsSection(caffeine: caffeine)
            case .home:      HomeSection(shortcuts: shortcuts)
            case .launcher:  LauncherSection()
            }
        }
        .id(section) // force re-identity → transition par section
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(x: 8)),
            removal: .opacity.combined(with: .offset(x: -8))
        ))
    }

    // section musique en pinned = lecteur (gauche) + paroles (droite), pleine largeur
    @ViewBuilder
    private var musicSection: some View {
        if let n = store.now {
            HStack(alignment: .top, spacing: 14) {
                musicPlayerPanel(n, compact: false)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "quote.bubble.fill")
                            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                        Text("Paroles").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Button { store.refresh() } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.4))
                        }.buttonStyle(.plain).help("Rafraîchir")
                    }
                    lyricsPanel(elapsed: n.elapsed)
                }
                .frame(width: 320)
            }
        } else { emptyPlaceholder }
    }

    private var miniPlayerRight: some View {
        Group {
            if let n = store.now {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if let a = n.artwork {
                            Image(nsImage: a).resizable().frame(width: 36, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(n.title).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white).lineLimit(1)
                            Text(n.artist).font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                        }
                    }
                    scrubber(n)
                    HStack(spacing: 14) {
                        controlButton("backward.fill", 12) { store.previous() }
                        controlButton(store.playing ? "pause.fill" : "play.fill", 16) { store.toggle() }
                        controlButton("forward.fill", 12) { store.next() }
                        Spacer()
                    }
                }
            } else {
                Text("—").font(.system(size: 10)).foregroundStyle(.white.opacity(0.3))
            }
        }
    }

    // MARK: Music player panel (used in hovered & in pinned music section)
    @ViewBuilder
    private func musicPlayerPanel(_ n: NowPlaying, compact: Bool) -> some View {
        let coverSize: CGFloat = compact ? 72 : 100
        HStack(alignment: .top, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                artwork(n, size: coverSize)
                // badge Spotify en bas à droite
                if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.spotify.client" }) {
                    Circle().fill(.white).frame(width: 14, height: 14)
                        .overlay(Image(systemName: "music.note")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.green))
                        .offset(x: 3, y: 3)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.title.isEmpty ? "—" : n.title)
                            .font(.system(size: compact ? 13 : 15, weight: .bold))
                            .foregroundStyle(.white).lineLimit(1)
                        Text(n.artist)
                            .font(.system(size: compact ? 11 : 12))
                            .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                        if !compact {
                            Text(n.album)
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                        }
                    }
                    Spacer()
                    // Share Spotify link
                    Button {
                        _ = SpotifyControl.copyCurrentTrackURL()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: compact ? 12 : 14))
                            .foregroundStyle(.white.opacity(0.6))
                    }.buttonStyle(.plain).help("Copier le lien Spotify")

                    Button { store.toggleLike() } label: {
                        Image(systemName: store.liked ? "heart.fill" : "heart")
                            .font(.system(size: compact ? 13 : 15))
                            .foregroundStyle(store.liked ? .pink : .white.opacity(0.6))
                    }.buttonStyle(.plain)
                }

                scrubber(n).padding(.top, 2)
                HStack {
                    Text(timeStr(scrubbing ?? n.elapsed))
                    Spacer()
                    Text("-" + timeStr(max(0, n.duration - (scrubbing ?? n.elapsed))))
                }
                .font(.system(size: compact ? 9 : 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))

                HStack(spacing: compact ? 12 : 20) {
                    controlButton("backward.fill", compact ? 13 : 16) { store.previous() }
                    controlButton(store.playing ? "pause.fill" : "play.fill", compact ? 18 : 24) { store.toggle() }
                    controlButton("forward.fill", compact ? 13 : 16) { store.next() }
                    Spacer()
                    if compact { volumeMini } else { EmptyView() }
                }
                .padding(.top, 4)

                if !compact { volumeRow.padding(.top, 2) }
            }
        }
    }

    private var volumeMini: some View {
        HStack(spacing: 4) {
            Image(systemName: volumeIcon).font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.65)).frame(width: 12)
            volumeSlider(width: 70, height: 3)
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: volumeIcon).font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.65)).frame(width: 14)
            volumeSlider(width: nil, height: 4)
        }
    }

    private var volumeIcon: String {
        store.volume == 0 ? "speaker.slash.fill" :
        store.volume < 0.4 ? "speaker.wave.1.fill" :
        store.volume < 0.75 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }

    private func volumeSlider(width: CGFloat?, height: CGFloat) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15)).frame(height: height)
                Capsule().fill(.white.opacity(0.85))
                    .frame(width: geo.size.width * CGFloat(store.volume), height: height)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let p = max(0, min(1, v.location.x / geo.size.width))
                store.setVolume(p)
            })
        }
        .frame(width: width, height: height + 8)
    }

    private func scrubber(_ n: NowPlaying) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15)).frame(height: 3)
                let p = (scrubbing ?? n.elapsed) / max(n.duration, 0.001)
                Capsule().fill(.white)
                    .frame(width: geo.size.width * CGFloat(max(0, min(1, p))), height: 3)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let pr = max(0, min(1, v.location.x / geo.size.width))
                    scrubbing = pr * n.duration
                }
                .onEnded { _ in
                    if let t = scrubbing { store.seek(to: t) }
                    scrubbing = nil
                })
        }
        .frame(height: 10)
    }

    @ViewBuilder
    private func lyricsPanel(elapsed: Double) -> some View {
        if !store.lyrics.isEmpty {
            SyncedLyricsView(lines: store.lyrics, elapsed: elapsed)
        } else if let plain = store.plainLyrics, !plain.isEmpty {
            ScrollView {
                Text(plain).font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 20)).foregroundStyle(.white.opacity(0.25))
                Text("Pas de paroles trouvées sur LRCLIB")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "music.note.list")
                .font(.system(size: 22)).foregroundStyle(.white.opacity(0.3))
            Text("Aucune lecture en cours")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func artwork(_ n: NowPlaying, size: CGFloat) -> some View {
        Group {
            if let art = n.artwork {
                Image(nsImage: art).resizable()
            } else {
                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08))
                    .overlay(Image(systemName: "music.note")
                        .foregroundStyle(.white.opacity(0.35)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func controlButton(_ symbol: String, _ pt: CGFloat,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: pt, weight: .semibold))
        }
        .buttonStyle(.plain).foregroundStyle(.white)
    }

    private func timeStr(_ t: Double) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t); return String(format: "%d:%02d", s/60, s%60)
    }
}

// MARK: - Synced lyrics

struct SyncedLyricsView: View {
    let lines: [LyricsFetcher.SyncedLine]
    let elapsed: Double

    private var currentIndex: Int {
        var idx = 0
        for (i, l) in lines.enumerated() where l.time <= elapsed { idx = i }
        return idx
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                        Text(l.text)
                            .font(.system(size: i == currentIndex ? 14 : 11,
                                          weight: i == currentIndex ? .semibold : .regular))
                            .foregroundStyle(i == currentIndex ? .white :
                                             .white.opacity(i == currentIndex - 1 || i == currentIndex + 1 ? 0.5 : 0.25))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(i)
                            .animation(.easeOut(duration: 0.25), value: currentIndex)
                    }
                }
            }
            .onChange(of: currentIndex) { idx in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(idx, anchor: .center) }
            }
        }
    }
}

// MARK: - Shape

struct NotchShape: Shape {
    var cornerRadius: CGFloat
    var animatableData: CGFloat { get { cornerRadius } set { cornerRadius = newValue } }
    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, rect.height / 2, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                       control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                       control: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
