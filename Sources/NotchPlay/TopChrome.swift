import SwiftUI
import AppKit
import EventKit

// MARK: - Barre du haut (tabs + statuts enrichis : météo, BT, batteries, meeting, etc.)

struct TopChrome: View {
    @Binding var section: PinnedSection
    @ObservedObject var caffeine: Caffeine
    @ObservedObject var store: PlayerStore
    @ObservedObject var weather = WeatherService.shared
    @ObservedObject var bluetooth = BluetoothBattery.shared
    @ObservedObject var cal = CalendarWatcher.shared
    @ObservedObject var net = NetworkMonitor.shared
    let onClose: () -> Void

    @State private var batHealth: BatteryHealth.Info = BatteryHealth.fetch()
    private let batteryTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                tabsPill
                Spacer()
                statusRow
            }
            // meeting banner si un event dans les 60 min
            if let ev = cal.nextEvent, ev.startDate.timeIntervalSinceNow < 3600 {
                meetingBanner(ev)
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: cal.nextEvent != nil)
        .onReceive(batteryTimer) { _ in
            batHealth = BatteryHealth.fetch()
        }
    }

    private func meetingBanner(_ ev: EKEvent) -> some View {
        let min = Int(ev.startDate.timeIntervalSinceNow / 60)
        return HStack(spacing: 6) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 10)).foregroundStyle(.blue)
            Text("Dans \(max(0, min)) min :").font(.system(size: 10)).foregroundStyle(.white.opacity(0.65))
            Text(ev.title ?? "Événement").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(.blue.opacity(0.15)))
    }

    private var tabsPill: some View {
        HStack(spacing: 3) {
            ForEach(PinnedSection.allCases) { s in
                Button { section = s } label: {
                    Image(systemName: s.icon)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(section == s ? .white : .white.opacity(0.4))
                        .frame(width: 26, height: 22)
                        .background(section == s ? Color.white.opacity(0.14) : .clear)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help(s.title)
            }
        }
        .padding(.horizontal, 5).padding(.vertical, 3)
        .background(Capsule().fill(.white.opacity(0.06)))
    }

    private var statusRow: some View {
        HStack(spacing: 7) {
            // météo
            if let t = weather.tempC {
                statusPill {
                    HStack(spacing: 3) {
                        Image(systemName: weather.symbol())
                            .font(.system(size: 9)).foregroundStyle(.white.opacity(0.75))
                        Text("\(Int(t.rounded()))°")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }.help(weather.city ?? "Météo")
            }

            // BT devices (2 max affichés)
            ForEach(Array(bluetooth.devices.prefix(2))) { d in
                if let p = d.batteryPct {
                    statusPill {
                        HStack(spacing: 3) {
                            Image(systemName: d.symbol).font(.system(size: 9))
                                .foregroundStyle(p < 20 ? .red : .white.opacity(0.75))
                            Text("\(p)%").font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }.help(d.name)
                }
            }

            // network throughput (download seulement pour éviter 2 pills)
            if net.downloadKBps > 1 || net.uploadKBps > 1 {
                statusPill {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down").font(.system(size: 8))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(formatKBps(net.downloadKBps))
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }.help(String(format: "↓ %.0f KB/s · ↑ %.0f KB/s", net.downloadKBps, net.uploadKBps))
            }

            // batterie Mac avec temps estimé
            statusPill {
                HStack(spacing: 3) {
                    Image(systemName: batHealth.isCharging ? "battery.100percent.bolt" : batteryIcon(for: batHealth.percent))
                        .font(.system(size: 9))
                        .foregroundStyle(batHealth.isCharging ? .green : .white.opacity(0.75))
                    Text("\(batHealth.percent)%")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .help(batteryTooltip())

            iconStatus(systemName: store.volume == 0 ? "speaker.slash.fill" :
                                   store.volume < 0.4 ? "speaker.wave.1.fill" :
                                   store.volume < 0.75 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")

            // screenshot rapide
            Button { ScreenshotTool.interactive() } label: {
                iconStatusRaw(systemName: "camera.viewfinder", tint: .white.opacity(0.55))
            }.buttonStyle(.plain).help("Capture d'écran (sélection)")

            // caffeine
            Button { caffeine.toggle() } label: {
                iconStatusRaw(systemName: caffeine.active ? "cup.and.saucer.fill" : "cup.and.saucer",
                              tint: caffeine.active ? .orange : .white.opacity(0.55))
            }.buttonStyle(.plain).help(caffeine.active ? "Désactiver l'écran éveillé" : "Garder l'écran éveillé")

            // settings
            Button { section = .settings } label: {
                iconStatusRaw(systemName: "ellipsis", tint: .white.opacity(0.55))
            }.buttonStyle(.plain)

            // close
            Button(action: onClose) {
                iconStatusRaw(systemName: "xmark", tint: .white.opacity(0.6))
            }.buttonStyle(.plain).help("Fermer (⌃⌥N)")
        }
    }

    private func iconStatus(systemName: String, dim: Bool = false) -> some View {
        iconStatusRaw(systemName: systemName, tint: .white.opacity(dim ? 0.3 : 0.55))
    }

    private func iconStatusRaw(systemName: String, tint: Color) -> some View {
        Circle()
            .fill(.white.opacity(0.06))
            .frame(width: 22, height: 22)
            .overlay(
                Image(systemName: systemName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
            )
    }

    private func statusPill<C: View>(@ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 2) { content() }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(.white.opacity(0.06)))
    }

    private func batteryIcon(for p: Int?) -> String {
        guard let p else { return "battery.0" }
        switch p {
        case ..<10:  return "battery.0"
        case ..<40:  return "battery.25"
        case ..<70:  return "battery.50"
        case ..<90:  return "battery.75"
        default:     return "battery.100"
        }
    }

    private func batteryTooltip() -> String {
        var parts: [String] = []
        if let t = batHealth.timeToEmptyMin, !batHealth.isCharging {
            parts.append("\(t / 60)h\(String(format: "%02d", t % 60)) restantes")
        } else if let t = batHealth.timeToFullMin, batHealth.isCharging {
            parts.append("\(t / 60)h\(String(format: "%02d", t % 60)) avant plein")
        }
        if let h = batHealth.healthPercent {
            parts.append("Santé \(h)%")
        }
        return parts.joined(separator: " · ")
    }

    private func formatKBps(_ v: Double) -> String {
        if v >= 1024 { return String(format: "%.1f MB", v / 1024) }
        return String(format: "%.0f KB", v)
    }
}
