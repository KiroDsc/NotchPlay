import Foundation
import AppKit

// *like/unlike sur Spotify — Spotify n'expose plus "add to library" en AppleScript,*
// *donc on envoie Cmd+S via System Events (shortcut officiel Spotify "Save to Liked Songs"/"Add to library").*
// *demande la permission Accessibility au premier usage.*
enum SpotifyControl {

    static var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.spotify.client" }
    }

    /// Récupère l'URL Spotify de la piste en cours et la copie dans le presse-papiers.
    /// Retourne le lien (https://open.spotify.com/track/...) ou nil.
    @discardableResult
    static func copyCurrentTrackURL() -> String? {
        guard isRunning else { return nil }
        let src = #"tell application "Spotify" to return spotify url of current track"#
        var err: NSDictionary?
        guard let script = NSAppleScript(source: src) else { return nil }
        let out = script.executeAndReturnError(&err)
        guard err == nil, var uri = out.stringValue else { return nil }
        // spotify:track:XYZ → https://open.spotify.com/track/XYZ
        if uri.hasPrefix("spotify:track:") {
            uri = "https://open.spotify.com/track/" + uri.replacingOccurrences(of: "spotify:track:", with: "")
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(uri, forType: .string)
        return uri
    }

    static func toggleLike() {
        guard isRunning else { return }
        let src = """
        tell application "System Events"
            tell process "Spotify"
                set frontmost to true
                delay 0.05
                keystroke "s" using command down
            end tell
        end tell
        """
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
    }
}
