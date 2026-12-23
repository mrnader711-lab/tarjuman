import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// English to Arabic with Google's free endpoint, and MyMemory as a backup.
public actor Translator {
    private var cache: [String: String] = [:]
    private let session: URLSession
    public init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        session = URLSession(configuration: c)
    }

    public func arabic(_ english: String) async throws -> String {
        if let hit = cache[english] { return hit }
        var ar = (try? await google(english)) ?? ""
        if ar.isEmpty { ar = (try? await myMemory(english)) ?? "" }
        guard !ar.isEmpty else { throw URLError(.cannotLoadFromNetwork) }
        if cache.count > 2000 { cache.removeAll() }
        cache[english] = ar
        return ar
    }

    func get(_ base: String, _ q: String) async throws -> Data {
        var comps = URLComponents(string: base)!
        comps.queryItems = (comps.queryItems ?? []) + [URLQueryItem(name: "q", value: q)]
        var req = URLRequest(url: comps.url!)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    func google(_ text: String) async throws -> String {
        let data = try await get("https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=ar&dt=t", text)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any], let segs = root.first as? [Any] else { return "" }
        return segs.compactMap { ($0 as? [Any])?.first as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func myMemory(_ text: String) async throws -> String {
        let data = try await get("https://api.mymemory.translated.net/get?langpair=en%7Car", text)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return ((obj?["responseData"] as? [String: Any])?["translatedText"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Translates a block. Dialogue keeps one line per speaker so the name can be coloured.
    public func translate(_ b: Block, simplifySlang: Bool = true) async throws -> Translation {
        let prep: (String) -> String = { simplifySlang ? Slang.plain($0) : $0 }
        if b.kind == .dialogue {
            let src = b.utterances.map { ($0.speaker.map { $0 + ": " } ?? "") + prep($0.text) }.joined(separator: "\n")
            let ar = try await arabic(src)
            var parts = ar.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if parts.count != b.utterances.count { parts = [parts.joined(separator: " ")] }
            var lines: [Utterance] = []
            for (i, p) in parts.enumerated() {
                let hadSpeaker = i < b.utterances.count && b.utterances[i].speaker != nil && parts.count == b.utterances.count
                if hadSpeaker, let r = p.range(of: ":") ?? p.range(of: "：") {
                    lines.append(Utterance(speaker: String(p[..<r.lowerBound]).trimmingCharacters(in: .whitespaces),
                                           text: String(p[r.upperBound...]).trimmingCharacters(in: .whitespaces)))
                } else if hadSpeaker {
                    lines.append(Utterance(speaker: b.utterances[i].speaker, text: p))
                } else {
                    lines.append(Utterance(speaker: nil, text: p))
                }
            }
            return Translation(kind: .dialogue, english: b.english, arabic: ar, lines: lines)
        }
        let ar = try await arabic(prep(b.english))
        return Translation(kind: b.kind, english: b.english, arabic: ar, lines: [Utterance(speaker: nil, text: ar)])
    }
}
