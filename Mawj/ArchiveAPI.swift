import Foundation

struct Flex: Decodable {
    let text: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            text = s
        } else if let a = try? c.decode([String].self) {
            text = a.joined(separator: ", ")
        } else {
            text = ""
        }
    }
}

struct ArchiveDoc: Decodable, Identifiable {
    let identifier: String
    let title: Flex?
    let creator: Flex?
    let mediatype: String?
    var id: String { identifier }
    var titleText: String { title?.text ?? identifier }
    var creatorText: String { creator?.text ?? "" }
}

private struct SearchResp: Decodable {
    struct R: Decodable { let docs: [ArchiveDoc] }
    let response: R
}

private struct MetaResp: Decodable {
    struct F: Decodable { let name: String; let format: String? }
    let files: [F]?
}

enum APIError: Error { case noPlayable, badURL }

enum ArchiveAPI {
    static func search(_ q: String) async throws -> [ArchiveDoc] {
        var comps = URLComponents(string: "https://archive.org/advancedsearch.php")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: "(\(q)) AND mediatype:(audio OR movies)"),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "mediatype"),
            URLQueryItem(name: "rows", value: "30"),
            URLQueryItem(name: "output", value: "json"),
        ]
        guard let url = comps.url else { throw APIError.badURL }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(SearchResp.self, from: data).response.docs
    }

    static func resolve(_ doc: ArchiveDoc) async throws -> Track {
        guard let url = URL(string: "https://archive.org/metadata/\(doc.identifier)") else { throw APIError.badURL }
        let (data, _) = try await URLSession.shared.data(from: url)
        let files = try JSONDecoder().decode(MetaResp.self, from: data).files ?? []
        let exts = ["mp3", "m4a", "mp4", "m4v"]
        for ext in exts {
            if let f = files.first(where: { $0.name.lowercased().hasSuffix("." + ext) }) {
                let enc = f.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? f.name
                return Track(title: doc.titleText,
                             subtitle: doc.creatorText,
                             url: "https://archive.org/download/\(doc.identifier)/\(enc)",
                             isVideo: ext == "mp4" || ext == "m4v")
            }
        }
        throw APIError.noPlayable
    }

    static func directTrack(_ s: String) -> Track? {
        guard let u = URL(string: s), let h = u.scheme, h == "https" else { return nil }
        let name = u.lastPathComponent.removingPercentEncoding ?? u.lastPathComponent
        let ext = u.pathExtension.lowercased()
        return Track(title: name.isEmpty ? s : name,
                     subtitle: u.host ?? "",
                     url: s,
                     isVideo: ["mp4", "m4v", "mov", "m3u8"].contains(ext))
    }

    static func isYouTube(_ s: String) -> Bool {
        let l = s.lowercased()
        return l.contains("youtube.com") || l.contains("youtu.be")
    }
}
