import Foundation
import SwiftUI
import AppKit

// MARK: - Services

enum Devtools {

    /// Kill tous les processus qui écoutent sur un port TCP.
    /// Retourne (killed_count, error_message?)
    static func killPort(_ port: Int) -> (Int, String?) {
        let lsof = runCmd("/usr/sbin/lsof", ["-ti", ":\(port)"]) ?? ""
        let pids = lsof.split(separator: "\n").compactMap { Int32($0) }
        guard !pids.isEmpty else { return (0, "Aucun process sur ce port") }
        var killed = 0
        for pid in pids {
            let r = kill(pid, SIGKILL)
            if r == 0 { killed += 1 }
        }
        return (killed, nil)
    }

    /// Flush DNS cache (nécessite sudo normalement, mais killall mDNSResponder marche en user).
    static func flushDNS() -> Bool {
        let t = Process()
        t.launchPath = "/usr/bin/killall"
        t.arguments = ["-HUP", "mDNSResponder"]
        do { try t.run(); return true } catch { return false }
    }

    // MARK: Hidden files toggle (Finder)

    static func hiddenFilesEnabled() -> Bool {
        guard let out = runCmd("/usr/bin/defaults",
                               ["read", "com.apple.Finder", "AppleShowAllFiles"])?
                        .trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return out == "1" || out.lowercased() == "true" || out.lowercased() == "yes"
    }

    static func setHiddenFiles(_ enabled: Bool) {
        _ = runCmd("/usr/bin/defaults",
                   ["write", "com.apple.Finder", "AppleShowAllFiles",
                    "-bool", enabled ? "TRUE" : "FALSE"])
        _ = runCmd("/usr/bin/killall", ["Finder"])
    }

    @discardableResult
    private static func runCmd(_ path: String, _ args: [String]) -> String? {
        let task = Process()
        task.launchPath = path
        task.arguments = args
        let pipe = Pipe(); task.standardOutput = pipe; task.standardError = Pipe()
        do { try task.run() } catch { return nil }
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Section view

struct DevtoolsSection: View {
    @State private var port: String = "3000"
    @State private var portResult: String = ""
    @State private var dnsResult: String = ""
    @State private var hiddenOn = Devtools.hiddenFilesEnabled()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Devtools")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))

            // Port killer
            card("Kill port TCP", icon: "bolt.slash.fill") {
                HStack(spacing: 6) {
                    TextField("3000", text: $port)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.08)))
                        .frame(width: 80)
                    Button {
                        guard let p = Int(port) else { portResult = "port invalide"; return }
                        let (n, err) = Devtools.killPort(p)
                        portResult = err ?? "Tué \(n) process"
                    } label: {
                        Text("Kill").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(.red.opacity(0.15)))
                    }.buttonStyle(.plain)
                    Spacer()
                    if !portResult.isEmpty {
                        Text(portResult).font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }

            // DNS flush
            card("Vider le cache DNS", icon: "arrow.triangle.2.circlepath") {
                HStack {
                    Button {
                        dnsResult = Devtools.flushDNS() ? "DNS vidé ✓" : "échec"
                    } label: {
                        Text("Flush DNS").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.1)))
                    }.buttonStyle(.plain)
                    Spacer()
                    if !dnsResult.isEmpty {
                        Text(dnsResult).font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }

            // Hidden files
            card("Fichiers cachés (Finder)", icon: hiddenOn ? "eye.fill" : "eye.slash.fill") {
                HStack {
                    Text(hiddenOn ? "Affichés" : "Masqués")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Button {
                        hiddenOn.toggle()
                        Devtools.setHiddenFiles(hiddenOn)
                    } label: {
                        ZStack {
                            Capsule().fill(hiddenOn ? Color.green.opacity(0.8) : .white.opacity(0.15))
                                .frame(width: 32, height: 18)
                            Circle().fill(.white).frame(width: 14, height: 14)
                                .offset(x: hiddenOn ? 7 : -7)
                        }
                    }.buttonStyle(.plain)
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func card<C: View>(_ title: String, icon: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
                Text(title).font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
            content()
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.04)))
    }
}
