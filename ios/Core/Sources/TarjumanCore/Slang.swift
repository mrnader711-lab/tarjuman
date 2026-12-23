import Foundation

/// Rewrites street and police talk into plain English first, because word-for-word
/// translation of slang reads wrong in Arabic ("I got eyes" -> "لدي عيون").
public enum Slang {
    static let rules: [(NSRegularExpression, String)] = [
        (#"\b(?:i |i'?ve |we )?(?:have )?got eyes on (him|her|them|you|it|the target|the suspect)\b"#, "I can see $1"),
        (#"\beyes on\b!?"#, "I see him!"),
        (#"\bi got eyes\b"#, "I can see him"),
        (#"\b(?:i |i'?ve |we )?(?:have )?got (?:a )?visual(?: on (?:him|her|them|it|the suspect))?\b"#, "I can see him"),
        (#"\bno visual( on [\w ]+)?\b"#, "I can't see him"),
        (#"\blost visual\b"#, "I lost sight of him"),
        (#"\b(move|haul) your ass\b"#, "hurry up"),
        (#"\bget your ass (over )?here\b"#, "come here"),
        (#"\bkick (his|her|your|their) ass\b"#, "beat $1"),
        (#"\bhis (sorry |dumb |fat )?ass\b"#, "him"),
        (#"\bher (sorry |dumb |fat )?ass\b"#, "her"),
        (#"\btheir (sorry |dumb |fat )?ass(es)?\b"#, "them"),
        (#"\byour (sorry |dumb |fat )?ass\b"#, "you"),
        (#"\bmy (sorry |dumb |fat )?ass\b"#, "me"),
        (#"\b(go )?suck (a|my) dick\b"#, "go to hell"),
        (#"\bwhat the (fuck|hell|shit)\b"#, "what is this"),
        (#"\bholy shit\b"#, "oh my god"),
        (#"\bfuck(ing)? (off|you)\b"#, "get lost"),
        (#"\bmotherfucker\b"#, "bastard"),
        (#"\bfucking\s*"#, ""),
        (#"\bfuck\b"#, "damn"),
        (#"\bshit\b"#, "damn"),
        (#"\bfreeze!"#, "don't move!"),
        (#"\bpull (the car )?over\b"#, "stop the car on the side"),
        (#"\bten[- ]four\b|\b10-4\b|\broger( that)?\b|\bcopy that\b"#, "understood"),
        (#"\bbackup\b"#, "reinforcements"),
        (#"\by'?all\b"#, "you all"),
        (#"\bgonna\b"#, "going to"),
        (#"\bwanna\b"#, "want to"),
        (#"\bgotta\b"#, "have to"),
        (#"\bain'?t\b"#, "is not"),
        (#"\bcuz\b|'cause\b"#, "because"),
        (#"\bdude\b|\bbro\b|\bhomie\b"#, "man"),
        (#"\bcops\b"#, "police"),
        (#"\bfeds\b"#, "federal agents"),
        (#"\bwhat'?s up\b"#, "how are you"),
        (#"\blet'?s (roll|bounce)\b"#, "let's go"),
        (#"\bnah\b"#, "no"),
        (#"\b(yeah|yup|yep)\b"#, "yes"),
    ].map { (try! NSRegularExpression(pattern: $0.0, options: [.caseInsensitive]), $0.1) }

    public static func plain(_ s: String) -> String {
        var out = s
        for (re, to) in rules {
            out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: to)
        }
        while out.contains("  ") { out = out.replacingOccurrences(of: "  ", with: " ") }
        return out.trimmingCharacters(in: .whitespaces)
    }
}
