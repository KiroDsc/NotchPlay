import Foundation
import AppKit

enum NowPlayingBridge {

    private static var artworkCache: (url: String, image: NSImage)?

    static func fetch(completion: @escaping (NowPlaying?) -> Void) {
        NSLog("[NP] fetch() start")
        MediaRemote.shared.fetchNowPlaying { n in
            if let n, !n.title.isEmpty {
                NSLog("[NP] MediaRemote OK: \(n.title) — \(n.artist)")
                completion(n); return
            }
            NSLog("[NP] MediaRemote returned nil/empty → AppleScript fallback")
            DispatchQueue.global(qos: .userInitiated).async {
                if let n = fetchSpotify() {
                    NSLog("[NP] Spotify AS OK: \(n.title) — \(n.artist)")
                    DispatchQueue.main.async { completion(n) }
                    return
                }
                if let n = fetchMusic() {
                    NSLog("[NP] Music AS OK: \(n.title)")
                    DispatchQueue.main.async { completion(n) }
                    return
                }
                NSLog("[NP] All sources returned nil")
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }

    static func isPlaying(completion: @escaping (Bool) -> Void) {
        MediaRemote.shared.isPlaying { p in
            if p { completion(true); return }
            DispatchQueue.global(qos: .userInitiated).async {
                if isAppRunning("com.spotify.client"),
                   runAS("tell application \"Spotify\" to return player state as text") == "playing" {
                    DispatchQueue.main.async { completion(true) }; return
                }
                if isAppRunning("com.apple.Music"),
                   runAS("tell application \"Music\" to return player state as text") == "playing" {
                    DispatchQueue.main.async { completion(true) }; return
                }
                DispatchQueue.main.async { completion(false) }
            }
        }
    }

    static func togglePlayPause() {
        MediaRemote.shared.send(.togglePlayPause)
        appleScriptCommand("playpause")
    }
    static func next() {
        MediaRemote.shared.send(.next)
        appleScriptCommand("next track")
    }
    static func previous() {
        MediaRemote.shared.send(.previous)
        appleScriptCommand("previous track")
    }
    static func seek(to seconds: Double) {
        MediaRemote.shared.seek(to: seconds)
        DispatchQueue.global(qos: .userInitiated).async {
            if isAppRunning("com.spotify.client") {
                _ = runAS("tell application \"Spotify\" to set player position to \(seconds)")
            } else if isAppRunning("com.apple.Music") {
                _ = runAS("tell application \"Music\" to set player position to \(seconds)")
            }
        }
    }

    private static func appleScriptCommand(_ cmd: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            if isAppRunning("com.spotify.client") {
                _ = runAS("tell application \"Spotify\" to \(cmd)")
            } else if isAppRunning("com.apple.Music") {
                _ = runAS("tell application \"Music\" to \(cmd)")
            }
        }
    }

    // MARK: - Spotify

    private static func fetchSpotify() -> NowPlaying? {
        NSLog("[NP] fetchSpotify: isRunning=\(isAppRunning("com.spotify.client"))")
        guard isAppRunning("com.spotify.client") else { return nil }

        let script = """
        tell application "Spotify"
            try
                if player state is stopped then return ""
                set trackName to name of current track
                set trackArtist to artist of current track
                set trackAlbum to album of current track
                set trackDur to (duration of current track) / 1000
                set trackPos to player position
                set playState to player state as text
                set artURL to ""
                try
                    set artURL to artwork url of current track
                end try
                return trackName & "||" & trackArtist & "||" & trackAlbum & "||" & (trackDur as text) & "||" & (trackPos as text) & "||" & playState & "||" & artURL
            on error errMsg
                return "ERR:" & errMsg
            end try
        end tell
        """

        let result = runASVerbose(script)
        NSLog("[NP] Spotify AS raw: '\(result ?? "<nil>")'")

        guard let out = result, !out.isEmpty, !out.hasPrefix("ERR:") else { return nil }
        let parts = out.components(separatedBy: "||")
        NSLog("[NP] Spotify AS parts count: \(parts.count)")
        guard parts.count >= 6 else { return nil }

        let artURL = parts.count >= 7 ? parts[6] : ""
        NSLog("[NP] artwork URL = '\(artURL)'")
        let image = fetchArtwork(from: artURL)
        NSLog("[NP] artwork image loaded: \(image != nil)")

        // *AppleScript renvoie les décimales avec virgule en FR → remplace par point*
        func f(_ s: String) -> Double {
            Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
        }

        return NowPlaying(
            title: parts[0], artist: parts[1], album: parts[2],
            duration: f(parts[3]),
            elapsed: f(parts[4]),
            rate: parts[5] == "playing" ? 1 : 0,
            artwork: image
        )
    }

    // MARK: - Music

    private static func fetchMusic() -> NowPlaying? {
        guard isAppRunning("com.apple.Music") else { return nil }
        let script = """
        tell application "Music"
            try
                if player state is stopped then return ""
                set trackName to name of current track
                set trackArtist to artist of current track
                set trackAlbum to album of current track
                set trackDur to duration of current track
                set trackPos to player position
                set playState to player state as text
                return trackName & "||" & trackArtist & "||" & trackAlbum & "||" & (trackDur as text) & "||" & (trackPos as text) & "||" & playState
            on error
                return ""
            end try
        end tell
        """
        guard let out = runAS(script), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        func f(_ s: String) -> Double {
            Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
        }
        return NowPlaying(
            title: parts[0], artist: parts[1], album: parts[2],
            duration: f(parts[3]),
            elapsed: f(parts[4]),
            rate: parts[5] == "playing" ? 1 : 0,
            artwork: nil
        )
    }

    private static func fetchArtwork(from url: String) -> NSImage? {
        guard !url.isEmpty else { return nil }
        if let cached = artworkCache, cached.url == url { return cached.image }
        guard let u = URL(string: url),
              let data = try? Data(contentsOf: u, options: [.uncached]),
              let img = NSImage(data: data) else { return nil }
        artworkCache = (url, img)
        return img
    }

    private static func isAppRunning(_ bundleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }

    // MARK: - Queue (Spotify uniquement)
    /// Les 3 prochaines pistes programmées. Spotify n'expose pas directement la queue en AppleScript,
    /// mais on peut lire les métadonnées via le titre/artiste de la piste suivante.
    /// Note : Spotify AppleScript ne donne PAS la vraie queue → on retourne nil pour l'instant.
    /// À remplacer par Spotify Web API si l'utilisateur configure un token.
    static func fetchQueue(completion: @escaping ([(title: String, artist: String)]) -> Void) {
        completion([])
    }

    @discardableResult
    private static func runAS(_ src: String) -> String? {
        var err: NSDictionary?
        guard let script = NSAppleScript(source: src) else { return nil }
        let out = script.executeAndReturnError(&err)
        if err != nil { return nil }
        return out.stringValue
    }

    /// variante loguée pour diag
    private static func runASVerbose(_ src: String) -> String? {
        var err: NSDictionary?
        guard let script = NSAppleScript(source: src) else {
            NSLog("[NP] runAS: NSAppleScript nil")
            return nil
        }
        let out = script.executeAndReturnError(&err)
        if let err {
            NSLog("[NP] runAS ERROR: \(err)")
            return nil
        }
        NSLog("[NP] runAS stringValue: '\(out.stringValue ?? "<nil>")' descriptorType=\(out.descriptorType)")
        return out.stringValue
    }
}
