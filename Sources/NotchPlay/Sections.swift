import SwiftUI
import AppKit

enum PinnedSection: String, CaseIterable, Identifiable {
    case home, music, clock, notes, clipboard, system, devtools, settings, launcher
    var id: Self { self }
    var icon: String {
        switch self {
        case .home:      return "house.fill"
        case .music:     return "music.note"
        case .clock:     return "clock.fill"
        case .notes:     return "checklist"
        case .clipboard: return "list.clipboard.fill"
        case .system:    return "chart.bar.fill"
        case .devtools:  return "hammer.fill"
        case .settings:  return "gearshape.fill"
        case .launcher:  return "square.grid.2x2.fill"
        }
    }
    var title: String {
        Loc.t("section.\(rawValue)")
    }
}

// MARK: - Clock + Minuteur

struct ClockSection: View {
    @ObservedObject var timer: CountdownTimer
    @ObservedObject var pomo = Pomodoro.shared
    @State private var now = Date()
    @State private var customMin: String = ""
    @State private var showingPomo = false
    private let dateTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private let fmtTime: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; f.locale = Locale(identifier: "fr_FR"); return f
    }()
    private let fmtDate: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEEE d MMMM"; f.locale = Locale(identifier: "fr_FR"); return f
    }()

    var body: some View {
        VStack(spacing: 10) {
            // sélecteur Minuteur / Pomodoro
            HStack(spacing: 6) {
                modeChip("Minuteur", active: !showingPomo) { showingPomo = false }
                modeChip("Pomodoro", active: showingPomo) { showingPomo = true }
                Spacer()
            }
            if showingPomo {
                pomoView
                    .transition(.opacity.combined(with: .offset(x: 10)))
            } else if let s = timer.state {
                timerView(state: s)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92).combined(with: .opacity),
                        removal: .scale(scale: 1.05).combined(with: .opacity)))
            } else {
                clockHeader
                presets
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: timer.state != nil)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: showingPomo)
        .onReceive(dateTimer) { now = $0 }
    }

    private func modeChip(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(active ? .white : .white.opacity(0.4))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(active ? Color.white.opacity(0.12) : .clear))
        }.buttonStyle(.plain)
    }

    private var pomoView: some View {
        VStack(spacing: 12) {
            Text(pomo.phase == .focus ? "Focus" :
                 pomo.phase == .break_ ? "Pause" : "Pomodoro")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))

            ZStack {
                Circle().stroke(.white.opacity(0.1), lineWidth: 5)
                    .frame(width: 120, height: 120)
                Circle().trim(from: 0, to: CGFloat(pomo.progress))
                    .stroke(pomo.phase == .focus ? Color.red.opacity(0.9) : Color.green.opacity(0.9),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 120, height: 120)
                    .animation(.linear(duration: 0.9), value: pomo.progress)
                VStack(spacing: 2) {
                    Text(format(pomo.remaining))
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit().foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text("\(pomo.completedToday) auj.")
                        .font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                }
            }

            HStack(spacing: 14) {
                if pomo.phase == .idle {
                    circleBtn(symbol: "play.fill") { pomo.startFocus() }
                } else {
                    circleBtn(symbol: "stop.fill") { pomo.stop() }
                }
            }

            Text("25 min focus · 5 min pause · auto-cycle")
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // affichage horloge quand pas de timer actif
    private var clockHeader: some View {
        VStack(spacing: 4) {
            Text(fmtTime.string(from: now))
                .font(.system(size: 42, weight: .thin, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Text(fmtDate.string(from: now).capitalized)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.top, 4)
    }

    private var presets: some View {
        VStack(spacing: 8) {
            Text("Minuteur rapide")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 6) {
                preset("1 min",  60)
                preset("5 min",  300)
                preset("10 min", 600)
                preset("25 min", 1500)
            }
            HStack(spacing: 6) {
                TextField("Durée en minutes", text: $customMin)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.08)))
                    .frame(width: 120)
                    .onSubmit { startCustom() }
                Button(action: startCustom) {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill").font(.system(size: 9))
                        Text("Démarrer").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func preset(_ label: String, _ s: TimeInterval) -> some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { timer.start(seconds: s) }
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .scaleEffect(1.0)
    }

    private func startCustom() {
        guard let m = Double(customMin.replacingOccurrences(of: ",", with: ".")), m > 0 else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            timer.start(seconds: m * 60)
        }
        customMin = ""
    }

    // vue minuteur actif avec ring + contrôles
    private func timerView(state s: CountdownTimer.State) -> some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.1), lineWidth: 5)
                    .frame(width: 120, height: 120)
                Circle()
                    .trim(from: 0, to: CGFloat(timer.progress))
                    .stroke(timer.isFinished ? Color.orange : Color.white,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 120, height: 120)
                    .animation(.linear(duration: 0.9), value: timer.progress)
                VStack(spacing: 2) {
                    Text(format(s.remaining))
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text(timer.isFinished ? "Terminé" : (s.running ? "En cours" : "En pause"))
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .scaleEffect(timer.isFinished ? 1.05 : 1.0)
            .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true),
                       value: timer.isFinished)

            HStack(spacing: 14) {
                circleBtn(symbol: s.running ? "pause.fill" : "play.fill") { timer.togglePause() }
                    .disabled(timer.isFinished)
                circleBtn(symbol: "stop.fill") {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { timer.reset() }
                }
            }
        }
    }

    private func circleBtn(symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Circle().fill(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s >= 3600 { return String(format: "%d:%02d:%02d", s/3600, (s%3600)/60, s%60) }
        return String(format: "%02d:%02d", s/60, s%60)
    }
}

// MARK: - Clipboard

struct ClipboardSection: View {
    @ObservedObject var monitor: ClipboardMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dernières copies")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            if monitor.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 22)).foregroundStyle(.white.opacity(0.25))
                    Text("Copie quelque chose — ça apparaîtra ici.")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(Array(monitor.items.enumerated()), id: \.offset) { i, it in
                            Button { monitor.copyBack(it) } label: {
                                HStack {
                                    Text(it)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.85))
                                        .lineLimit(2).multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.4))
                                }
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .background(.white.opacity(0.05))
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.9).combined(with: .opacity),
                                removal: .opacity))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - System (CPU / RAM / BT devices détaillés)

struct SystemSection: View {
    @ObservedObject var monitor = SystemMonitor.shared
    @ObservedObject var bt = BluetoothBattery.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Système").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            gauge(label: "CPU", value: monitor.cpuPercent, suffix: "%",
                  color: monitor.cpuPercent > 80 ? .red : .white)
            gauge(label: "RAM", value: monitor.ramPercent, suffix: "%",
                  color: monitor.ramPercent > 85 ? .orange : .white,
                  detail: String(format: "%.1f / %.1f Go", monitor.ramUsedGB, monitor.ramTotalGB))

            if !bt.devices.isEmpty {
                Divider().background(.white.opacity(0.1))
                Text("Bluetooth").font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(bt.devices) { d in
                    HStack {
                        Image(systemName: d.symbol).font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.7)).frame(width: 18)
                        Text(d.name).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                        Spacer()
                        if let p = d.batteryPct {
                            Text("\(p)%").font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(p < 20 ? .red : .white.opacity(0.85))
                        } else {
                            Text("—").font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.white.opacity(0.04)).cornerRadius(6)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { monitor.start(); bt.start() }
    }

    private func gauge(label: String, value: Double, suffix: String,
                       color: Color, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text("\(Int(value))\(suffix)")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(color)
                    .contentTransition(.numericText())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1)).frame(height: 5)
                    Capsule().fill(color.gradient)
                        .frame(width: max(0, geo.size.width * CGFloat(value / 100)), height: 5)
                        .animation(.easeOut(duration: 0.4), value: value)
                }
            }
            .frame(height: 5)
            if let d = detail {
                Text(d).font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

// MARK: - Settings

struct SettingsSection: View {
    @ObservedObject var caffeine: Caffeine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Réglages").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            toggleRow("Garder l'écran éveillé (caffeine)",
                      on: caffeine.active) { caffeine.toggle() }
            infoRow(Loc.t("set.version"), "2.3")
            infoRow("Source now playing", "Spotify AppleScript")
            infoRow("Paroles", "LRCLIB")
            Spacer()
            Text("Open-source. Pas de télémétrie.")
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.35))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func toggleRow(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                ZStack {
                    Capsule().fill(on ? Color.green.opacity(0.8) : .white.opacity(0.15))
                        .frame(width: 28, height: 16)
                    Circle().fill(.white).frame(width: 12, height: 12)
                        .offset(x: on ? 6 : -6)
                        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: on)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.white.opacity(0.04)).cornerRadius(6)
        }
        .buttonStyle(.plain)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            Spacer()
            Text(value).font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
    }
}

// MARK: - Home — raccourcis apps configurables

struct HomeSection: View {
    @ObservedObject var shortcuts: AppShortcuts
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Raccourcis")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { editing.toggle() }
                } label: {
                    Text(editing ? "OK" : "Modifier")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(Capsule().fill(.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            if shortcuts.bundleIDs.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "plus.app")
                        .font(.system(size: 30)).foregroundStyle(.white.opacity(0.3))
                    Text("Ajoute tes apps favorites")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                    Button { shortcuts.pickAndAdd() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 10))
                            Text("Ajouter une app").font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(.white))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 8)], spacing: 10) {
                        ForEach(shortcuts.bundleIDs, id: \.self) { bid in
                            appTile(bid: bid)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.6).combined(with: .opacity),
                                    removal: .scale(scale: 0.6).combined(with: .opacity)))
                        }
                        if editing {
                            Button { shortcuts.pickAndAdd() } label: {
                                VStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 10)
                                        .strokeBorder(.white.opacity(0.2),
                                                      style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                        .frame(width: 42, height: 42)
                                        .overlay(Image(systemName: "plus")
                                            .font(.system(size: 18))
                                            .foregroundStyle(.white.opacity(0.4)))
                                    Text("Ajouter").font(.system(size: 8))
                                        .foregroundStyle(.white.opacity(0.4))
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.spring(response: 0.4, dampingFraction: 0.78), value: shortcuts.bundleIDs)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: editing)
    }

    @ViewBuilder
    private func appTile(bid: String) -> some View {
        if let info = shortcuts.info(for: bid) {
            ZStack(alignment: .topTrailing) {
                Button { shortcuts.launch(bid) } label: {
                    VStack(spacing: 4) {
                        Image(nsImage: info.icon).resizable()
                            .frame(width: 42, height: 42)
                            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                        Text(info.name)
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)

                if editing {
                    Button {
                        withAnimation { shortcuts.remove(bid) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.red, .white)
                            .background(Circle().fill(.black).scaleEffect(0.8))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -6)
                }
            }
            .padding(2)
            // léger wobble en mode édition — effet iOS
            .rotationEffect(.degrees(editing ? (bid.hashValue % 2 == 0 ? 1.5 : -1.5) : 0))
            .animation(editing ?
                .easeInOut(duration: 0.25).repeatForever(autoreverses: true) :
                .default, value: editing)
        }
    }
}

// MARK: - Launcher

struct LauncherSection: View {
    @State private var apps: [NSRunningApplication] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Apps ouvertes")
                .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 6)], spacing: 6) {
                    ForEach(apps, id: \.processIdentifier) { app in
                        Button { app.activate(options: [.activateIgnoringOtherApps]) } label: {
                            VStack(spacing: 3) {
                                if let img = app.icon {
                                    Image(nsImage: img).resizable().frame(width: 36, height: 36)
                                }
                                Text(app.localizedName ?? "")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { refresh() }
    }

    private func refresh() {
        apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
}
