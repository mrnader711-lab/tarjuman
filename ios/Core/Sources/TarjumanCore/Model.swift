import Foundation

/// One line of text found on screen. Coordinates are 0...1 with the origin at the top left.
public struct TextLine: Equatable {
    public var text: String
    public var x: Double, y: Double, w: Double, h: Double
    public var confidence: Double

    public init(_ text: String, x: Double, y: Double, w: Double, h: Double, confidence: Double = 1) {
        self.text = text; self.x = x; self.y = y; self.w = w; self.h = h; self.confidence = confidence
    }
    public var cx: Double { x + w / 2 }
    public var cy: Double { y + h / 2 }
    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
}

/// What kind of text a block is, with the Arabic label shown before its translation.
public enum Kind: String, Codable, CaseIterable {
    case dialogue, phone, book, mission, help, menu, other

    public var label: String {
        switch self {
        case .dialogue: return "ترجمة الحوار"
        case .phone: return "ترجمة رسائل الجوال"
        case .book: return "ترجمة الكتاب / الصفحة"
        case .mission: return "ترجمة المهمة"
        case .help: return "ترجمة التعليمات"
        case .menu: return "ترجمة القائمة"
        case .other: return "ترجمة نص على الشاشة"
        }
    }
}

/// One spoken line inside a dialogue block.
public struct Utterance: Codable, Equatable {
    public var speaker: String?
    public var text: String
    public init(speaker: String?, text: String) { self.speaker = speaker; self.text = text }
}

/// A group of lines that belong together (one subtitle, one phone screen, one book page...).
public struct Block: Equatable {
    public var kind: Kind
    public var english: String
    public var utterances: [Utterance]  // filled for dialogue; one entry without speaker otherwise
    public var lines: [TextLine]
    public init(kind: Kind, english: String, utterances: [Utterance], lines: [TextLine]) {
        self.kind = kind; self.english = english; self.utterances = utterances; self.lines = lines
    }
}

/// What the broadcast extension sends to the app for each new translation.
public struct Translation: Codable, Equatable {
    public var kind: Kind
    public var english: String
    public var arabic: String
    /// Dialogue only: Arabic speaker name + Arabic text, in order.
    public var lines: [Utterance]
    public var time: Date
    public init(kind: Kind, english: String, arabic: String, lines: [Utterance], time: Date = Date()) {
        self.kind = kind; self.english = english; self.arabic = arabic; self.lines = lines; self.time = time
    }
}

/// Envelope on the socket between the extension and the app.
public struct Packet: Codable {
    public enum Event: String, Codable { case started, stopped, translation, status }
    public var event: Event
    public var translation: Translation?
    public var message: String?
    public init(event: Event, translation: Translation? = nil, message: String? = nil) {
        self.event = event; self.translation = translation; self.message = message
    }
}

public enum Link {
    /// Loopback port the app listens on. Extension and app talk over a local socket, which keeps
    /// working when Sideloadly re-signs the app (App Group IDs can change during re-signing).
    public static let port: UInt16 = 47_931
}
