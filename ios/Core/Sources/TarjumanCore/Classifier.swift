import Foundation

/// Groups the lines read from one screen into blocks and decides what each block is:
/// a subtitle (with the speaker's name), phone messages, a book or page, a mission objective,
/// a help box, a menu, or other on-screen text. It works from layout only, so it suits most
/// open-world games, not just one.
public enum Classifier {
    static let speakerRe = try! NSRegularExpression(pattern: #"^([A-Z][A-Za-z.'\- ]{0,24}?)\s*[:;]\s*(.+)$"#)
    static let missionVerbs: Set<String> = [
        "go", "get", "follow", "lose", "take", "drive", "find", "kill", "enter", "return", "wait", "collect",
        "reach", "escape", "head", "meet", "pick", "steal", "deliver", "chase", "use", "press", "hold", "defend",
        "protect", "destroy", "eliminate", "fly", "park", "leave", "stay", "evade", "search", "board", "climb",
        "talk", "call", "answer", "buy", "investigate", "locate", "rob", "drop", "bring", "catch", "photograph",
    ]

    public static func classify(_ raw: [TextLine]) -> [Block] {
        let lines = raw.compactMap(clean)
        return cluster(lines).compactMap(make)
    }

    /// Strips OCR junk and drops lines that are not real words (HUD numbers, icons).
    static func clean(_ l: TextLine) -> TextLine? {
        guard l.confidence >= 0.3 else { return nil }
        var t = l.text
        for ch in ["|", "_", "~", "=", "<", ">", "{", "}", "[", "]", "\\", "@", "#", "^", "*", "+", "©", "®", "™", "•"] {
            t = t.replacingOccurrences(of: ch, with: " ")
        }
        t = t.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'")
        while t.contains("  ") { t = t.replacingOccurrences(of: "  ", with: " ") }
        t = t.trimmingCharacters(in: .whitespaces)
        let letters = t.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count
        let visible = t.unicodeScalars.filter { !CharacterSet.whitespaces.contains($0) }.count
        guard letters >= 2, visible > 0, Double(letters) / Double(visible) >= 0.5 else { return nil }
        var out = l; out.text = t
        return out
    }

    /// Lines that sit close under each other and overlap sideways belong to one block.
    static func cluster(_ lines: [TextLine]) -> [[TextLine]] {
        let sorted = lines.sorted { $0.y < $1.y }
        var parent = Array(sorted.indices)
        func find(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        for i in sorted.indices {
            for j in sorted.indices where j > i {
                let a = sorted[i], b = sorted[j]
                let hMax = max(a.h, b.h), hMin = max(min(a.h, b.h), 0.0001)
                if b.y - a.maxY > hMax * 1.3 { continue }
                if hMax / hMin > 1.7 { continue }
                let overlap = min(a.maxX, b.maxX) - max(a.x, b.x)
                if overlap <= 0 && abs(a.cx - b.cx) > 0.08 && abs(a.x - b.x) > 0.04 { continue }
                parent[find(j)] = find(i)
            }
        }
        var groups: [Int: [TextLine]] = [:]
        for i in sorted.indices { groups[find(i), default: []].append(sorted[i]) }
        return groups.values.map { $0.sorted { $0.y == $1.y ? $0.x < $1.x : $0.y < $1.y } }
            .sorted { ($0.first?.y ?? 0) < ($1.first?.y ?? 0) }
    }

    static func speaker(_ text: String) -> (String, String)? {
        let r = NSRange(text.startIndex..., in: text)
        guard let m = speakerRe.firstMatch(in: text, range: r),
              let n = Range(m.range(at: 1), in: text), let t = Range(m.range(at: 2), in: text) else { return nil }
        let name = String(text[n]).trimmingCharacters(in: .whitespaces)
        guard name.split(separator: " ").count <= 3 else { return nil }
        return (name, String(text[t]).trimmingCharacters(in: .whitespaces))
    }

    static func make(_ ls: [TextLine]) -> Block? {
        guard !ls.isEmpty else { return nil }
        let minX = ls.map(\.x).min()!, maxX = ls.map(\.maxX).max()!
        let minY = ls.map(\.y).min()!, maxY = ls.map(\.maxY).max()!
        let width = maxX - minX, cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        let n = ls.count
        let avgChars = Double(ls.map { $0.text.count }.reduce(0, +)) / Double(n)
        let centered = ls.allSatisfy { abs($0.cx - 0.5) < 0.16 }
        let texts = ls.map(\.text)
        let hasSpeaker = texts.contains { speaker($0) != nil }

        let kind: Kind
        if cy > 0.62 && centered && n <= 4 {
            if hasSpeaker { kind = .dialogue }
            else if let first = texts.first?.split(separator: " ").first?.lowercased(),
                    missionVerbs.contains(first.trimmingCharacters(in: .punctuationCharacters)) { kind = .mission }
            else { kind = .dialogue }
        } else if maxY < 0.42 && cx < 0.42 && width < 0.45 {
            kind = .help
        } else if width <= 0.34 && n >= 2 && abs(cx - 0.5) > 0.06 {
            kind = .phone
        } else if n >= 4 && avgChars >= 26 {
            kind = .book
        } else if n >= 3 && avgChars < 22 {
            kind = .menu
        } else if hasSpeaker {
            kind = .dialogue
        } else {
            kind = .other
        }

        var utts: [Utterance] = []
        var english: String
        switch kind {
        case .dialogue:
            for t in texts {
                if let sp = speaker(t) { utts.append(Utterance(speaker: sp.0, text: sp.1)) }
                else if !utts.isEmpty { utts[utts.count - 1].text += " " + t }
                else { utts.append(Utterance(speaker: nil, text: t)) }
            }
            english = utts.map { ($0.speaker.map { $0 + ": " } ?? "") + $0.text }.joined(separator: "\n")
        case .book, .mission, .help, .other:
            english = joinParagraph(texts)
            utts = [Utterance(speaker: nil, text: english)]
        case .phone, .menu:
            english = texts.joined(separator: "\n")
            utts = [Utterance(speaker: nil, text: english)]
        }
        // a lone short word on screen is usually a HUD label, not something worth translating
        let letters = english.filter { $0.isLetter }.count
        if kind == .other && (letters < 8 || !english.contains(" ")) { return nil }
        return Block(kind: kind, english: english, utterances: utts, lines: ls)
    }

    /// Joins wrapped lines back into one paragraph, mending words split with a hyphen.
    static func joinParagraph(_ texts: [String]) -> String {
        var out = ""
        for t in texts {
            if out.hasSuffix("-") { out.removeLast(); out += t }
            else { out += (out.isEmpty ? "" : " ") + t }
        }
        return out
    }
}

/// Text similarity from 0 to 1 using letters only, so OCR noise in punctuation doesn't matter.
public func similarity(_ a: String, _ b: String) -> Double {
    let x = Array(a.lowercased().filter { $0.isLetter }.prefix(500))
    let y = Array(b.lowercased().filter { $0.isLetter }.prefix(500))
    if x.isEmpty || y.isEmpty { return 0 }
    if x == y { return 1 }
    var prev = Array(0...y.count)
    var cur = [Int](repeating: 0, count: y.count + 1)
    for i in 1...x.count {
        cur[0] = i
        for j in 1...y.count {
            cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
        }
        swap(&prev, &cur)
    }
    return 1 - Double(prev[y.count]) / Double(max(x.count, y.count))
}

/// Decides when a block is new enough to translate: it must read the same on two screens in a row
/// (so half-drawn or misread text is skipped) and differ from what was last sent for that kind.
public final class Stabilizer {
    private var previous: [Kind: String] = [:]
    private var sent: [Kind: String] = [:]
    private var missing: [Kind: Int] = [:]
    public init() {}

    public func accept(_ blocks: [Block]) -> [Block] {
        var out: [Block] = []
        var seen = Set<Kind>()
        // several blocks of one kind on one screen: treat them as one, in reading order
        var merged: [Kind: Block] = [:]
        var order: [Kind] = []
        for b in blocks {
            if var m = merged[b.kind] {
                m.english += "\n" + b.english; m.utterances += b.utterances; m.lines += b.lines
                merged[b.kind] = m
            } else { merged[b.kind] = b; order.append(b.kind) }
        }
        for k in order {
            guard let b = merged[k] else { continue }
            seen.insert(k)
            missing[k] = 0
            let stable = similarity(b.english, previous[k] ?? "") >= 0.85
            previous[k] = b.english
            if stable && similarity(b.english, sent[k] ?? "") < 0.8 {
                sent[k] = b.english
                out.append(b)
            }
        }
        for k in Kind.allCases where !seen.contains(k) {
            previous[k] = nil
            missing[k, default: 0] += 1
            if missing[k]! >= 6 { sent[k] = nil }  // gone for a few seconds: allow it again
        }
        return out
    }
}
