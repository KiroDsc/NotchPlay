import Foundation
import AppKit

// *framework privé — stable depuis macOS 10.12, utilisé par Notchy, NepTunes, SilentKnight, boring.notch, etc.*
final class MediaRemote {
    typealias GetNowPlayingInfo       = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
    typealias GetIsPlaying            = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    typealias SendCommand             = @convention(c) (Int, [AnyHashable: Any]?) -> Void
    typealias SetElapsedTime          = @convention(c) (Double) -> Void
    typealias RegisterForNotifs       = @convention(c) (DispatchQueue) -> Void

    static let shared = MediaRemote()

    private let handle: UnsafeMutableRawPointer?
    private let getInfo: GetNowPlayingInfo?
    private let getPlaying: GetIsPlaying?
    private let sendCmd: SendCommand?
    private let setElapsed: SetElapsedTime?
    private let registerNotifs: RegisterForNotifs?

    enum Command: Int { case play = 0, pause = 1, togglePlayPause = 2, next = 4, previous = 5 }

    static let infoDidChange     = Notification.Name("kMRMediaRemoteNowPlayingInfoDidChangeNotification")
    static let playingDidChange  = Notification.Name("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification")

    private init() {
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
        getInfo        = MediaRemote.sym(handle, "MRMediaRemoteGetNowPlayingInfo")
        getPlaying     = MediaRemote.sym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying")
        sendCmd        = MediaRemote.sym(handle, "MRMediaRemoteSendCommand")
        setElapsed     = MediaRemote.sym(handle, "MRMediaRemoteSetElapsedTime")
        registerNotifs = MediaRemote.sym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications")
        registerNotifs?(.main)
    }

    private static func sym<T>(_ h: UnsafeMutableRawPointer?, _ name: String) -> T? {
        guard let h, let s = dlsym(h, name) else { return nil }
        return unsafeBitCast(s, to: T.self)
    }

    func fetchNowPlaying(_ completion: @escaping (NowPlaying?) -> Void) {
        guard let getInfo else { completion(nil); return }
        getInfo(.main) { dict in
            guard !dict.isEmpty else { completion(nil); return }
            let title    = dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
            let artist   = dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
            let album    = dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
            let duration = dict["kMRMediaRemoteNowPlayingInfoDuration"] as? Double ?? 0
            let elapsed  = dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double ?? 0
            let rate     = dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double ?? 0
            let artData  = dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
            let image    = artData.flatMap { NSImage(data: $0) }
            completion(NowPlaying(title: title, artist: artist, album: album,
                                  duration: duration, elapsed: elapsed, rate: rate,
                                  artwork: image))
        }
    }

    func isPlaying(_ completion: @escaping (Bool) -> Void) {
        getPlaying?(.main) { completion($0) }
    }

    func send(_ c: Command) { sendCmd?(c.rawValue, nil) }

    /// scrub — déplace la tête de lecture à `seconds` (marche sur Music, Spotify l'ignore parfois selon la version)
    func seek(to seconds: Double) { setElapsed?(seconds) }
}

struct NowPlaying: Equatable {
    var title, artist, album: String
    var duration, elapsed, rate: Double
    var artwork: NSImage?
    static func == (l: NowPlaying, r: NowPlaying) -> Bool {
        l.title == r.title && l.artist == r.artist && l.album == r.album &&
        l.duration == r.duration && l.rate == r.rate
    }
}
