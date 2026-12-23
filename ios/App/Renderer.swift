import UIKit

/// Draws the Arabic translation as a picture: a coloured label saying what it is
/// ("ترجمة رسائل الجوال:"), then the text. Dialogue shows each speaker's name in their own colour.
enum Renderer {
    static let width: CGFloat = 1280
    static let background = UIColor(red: 0.07, green: 0.04, blue: 0.12, alpha: 1)
    static let labelColor = UIColor(red: 0.10, green: 0.89, blue: 0.78, alpha: 1)
    static let palette: [UIColor] = [
        UIColor(red: 1.00, green: 0.81, blue: 0.29, alpha: 1),  // yellow
        UIColor(red: 1.00, green: 0.56, blue: 0.76, alpha: 1),  // pink
        UIColor(red: 0.50, green: 0.83, blue: 1.00, alpha: 1),  // blue
        UIColor(red: 0.62, green: 1.00, blue: 0.54, alpha: 1),  // green
        UIColor(red: 1.00, green: 0.66, blue: 0.36, alpha: 1),  // orange
        UIColor(red: 0.79, green: 0.63, blue: 1.00, alpha: 1),  // purple
    ]

    /// Same name, same colour, every time.
    static func color(for name: String) -> UIColor {
        var h: UInt32 = 5381
        for u in name.unicodeScalars { h = (h &* 33) &+ u.value }
        return palette[Int(h % UInt32(palette.count))]
    }

    static func plainArabic(_ t: Translation) -> String {
        guard t.kind == .dialogue else { return t.arabic }
        return t.lines.map { ($0.speaker.map { $0 + ": " } ?? "") + $0.text }.joined(separator: "\n")
    }

    static func text(_ items: [Translation], fontSize: CGFloat, showEnglish: Bool, placeholder: String) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.alignment = .right
        para.baseWritingDirection = .rightToLeft
        para.lineSpacing = fontSize * 0.15
        para.paragraphSpacing = fontSize * 0.25
        let out = NSMutableAttributedString()
        func add(_ s: String, _ font: UIFont, _ color: UIColor, _ p: NSParagraphStyle = para) {
            out.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p]))
        }
        if items.isEmpty {
            add(placeholder, .systemFont(ofSize: fontSize * 0.7, weight: .semibold), UIColor(white: 0.75, alpha: 1))
            return out
        }
        let body = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        for (i, t) in items.enumerated() {
            if i > 0 { add("\n", .systemFont(ofSize: fontSize * 0.4), .clear) }
            add(t.kind.label + ":\n", .systemFont(ofSize: fontSize * 0.62, weight: .heavy), labelColor)
            if t.kind == .dialogue {
                for (j, u) in t.lines.enumerated() {
                    if let who = u.speaker {
                        add(who + ": ", body, color(for: who))
                    }
                    add(u.text + (j < t.lines.count - 1 ? "\n" : ""), body, .white)
                }
            } else {
                let long = t.arabic.count > 220
                add(t.arabic, long ? .systemFont(ofSize: fontSize * 0.75, weight: .semibold) : body, .white)
            }
            if showEnglish {
                let lp = NSMutableParagraphStyle(); lp.alignment = .left; lp.baseWritingDirection = .leftToRight
                add("\n" + t.english, .systemFont(ofSize: fontSize * 0.5), UIColor(white: 0.7, alpha: 1), lp)
            }
        }
        return out
    }

    static func image(_ items: [Translation], fontSize: CGFloat, showEnglish: Bool, placeholder: String) -> UIImage {
        let s = text(items, fontSize: fontSize, showEnglish: showEnglish, placeholder: placeholder)
        let pad: CGFloat = 36
        let bounds = s.boundingRect(with: CGSize(width: width - pad * 2, height: 4000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let height = min(1800, max(240, ceil(bounds.height) + pad * 2))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let size = CGSize(width: width, height: (height / 2).rounded() * 2)
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            background.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            s.draw(with: CGRect(x: pad, y: pad, width: width - pad * 2, height: size.height - pad * 2),
                   options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
    }
}
