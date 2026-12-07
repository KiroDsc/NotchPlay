import Foundation

// *paroles synchronisées via LRCLIB — API publique gratuite, zéro clé, format LRC standard.*
// *https://lrclib.net*
enum LyricsFetcher {

    struct SyncedLine: Identifiable {
        let id = UUID()
        let time: Double   // secondes
        let text: String
    }

    struct Result {
        var plain: String?
        var synced: [SyncedLine]
    }

    static func fetch(artist: String, title: String, album: String, duration: Double,
                      completion: @escaping (Result?) -> Void) {
        guard !artist.isEmpty, !title.isEmpty else { completion(nil); return }

        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            .init(name: "artist_name", value: artist),
            .init(name: "track_name", value: title),
            .init(name: "album_name", value: album),
            .init(name: "duration", value: String(Int(duration)))
        ]
        guard let url = comps.url else { completion(nil); return }

        var req = URLRequest(url: url)
        req.setValue("NotchPlay v1 (github.com/local)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 6

        URLSession.shared.dataTask(with: req) { data, resp, _ in
            guard let data,
                  let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else {
                // fallback — recherche moins stricte si la correspondance exacte rate
                searchFallback(artist: artist, title: title, completion: completion)
                return
            }
            let plain  = json["plainLyrics"]  as? String
            let synced = parseLRC(json["syncedLyrics"] as? String ?? "")
            completion(Result(plain: plain, synced: synced))
        }.resume()
    }

    private static func searchFallback(artist: String, title: String,
                                       completion: @escaping (Result?) -> Void) {
        var comps = URLComponents(string: "https://lrclib.net/api/search")!
        comps.queryItems = [.init(name: "track_name", value: title),
                            .init(name: "artist_name", value: artist)]
        guard let url = comps.url else { completion(nil); return }

        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data,
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let first = arr.first else { completion(nil); return }
            let plain  = first["plainLyrics"]  as? String
            let synced = parseLRC(first["syncedLyrics"] as? String ?? "")
            completion(Result(plain: plain, synced: synced))
        }.resume()
    }

    /// parse "[mm:ss.cc] text" → lignes triées
    static func parseLRC(_ text: String) -> [SyncedLine] {
        var out: [SyncedLine] = []
        let pattern = #"\[(\d+):(\d+)(?:\.(\d+))?\](.*)"#
        let re = try? NSRegularExpression(pattern: pattern)
        for line in text.split(separator: "\n") {
            let s = String(line)
            let range = NSRange(s.startIndex..., in: s)
            re?.enumerateMatches(in: s, range: range) { m, _, _ in
                guard let m, m.numberOfRanges >= 5 else { return }
                func grp(_ i: Int) -> String {
                    guard let r = Range(m.range(at: i), in: s) else { return "" }
                    return String(s[r])
                }
                let mm = Double(grp(1)) ?? 0
                let ss = Double(grp(2)) ?? 0
                let cc = Double(grp(3)) ?? 0
                let t  = mm * 60 + ss + cc / pow(10.0, Double(grp(3).count))
                let txt = grp(4).trimmingCharacters(in: .whitespaces)
                if !txt.isEmpty { out.append(SyncedLine(time: t, text: txt)) }
            }
        }
        return out.sorted { $0.time < $1.time }
    }
}
