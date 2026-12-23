import XCTest
@testable import TarjumanCore

/// Layouts modelled on a 16:9 game screen.
final class ClassifierTests: XCTestCase {
    func line(_ t: String, cx: Double, y: Double, w: Double? = nil, h: Double = 0.035) -> TextLine {
        let width = w ?? min(0.9, Double(t.count) * 0.0095)
        return TextLine(t, x: cx - width / 2, y: y, w: width, h: h)
    }

    func testSubtitleWithSpeaker() {
        let b = Classifier.classify([
            line("Jason: I got eyes on him. He's heading", cx: 0.5, y: 0.82),
            line("to the docks, so get over here.", cx: 0.5, y: 0.86),
        ])
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(b[0].kind, .dialogue)
        XCTAssertEqual(b[0].utterances.first?.speaker, "Jason")
        XCTAssertEqual(b[0].utterances.first?.text, "I got eyes on him. He's heading to the docks, so get over here.")
    }

    func testTwoSpeakers() {
        let b = Classifier.classify([
            line("Lucia: Where have you been?", cx: 0.5, y: 0.82),
            line("Jason: Around.", cx: 0.5, y: 0.86),
        ])
        XCTAssertEqual(b.first?.utterances.map { $0.speaker }, ["Lucia", "Jason"])
    }

    func testMissionObjective() {
        let b = Classifier.classify([line("Go to the Vice City docks.", cx: 0.5, y: 0.88)])
        XCTAssertEqual(b.first?.kind, .mission)
    }

    func testHelpBoxTopLeft() {
        let b = Classifier.classify([
            TextLine("Press R1 to take cover behind", x: 0.03, y: 0.05, w: 0.27, h: 0.03),
            TextLine("walls and other objects.", x: 0.03, y: 0.085, w: 0.22, h: 0.03),
        ])
        XCTAssertEqual(b.first?.kind, .help)
    }

    func testPhoneMessagesOnRight() {
        let b = Classifier.classify([
            TextLine("Lucia", x: 0.70, y: 0.40, w: 0.08, h: 0.03),
            TextLine("Meet me at the diner", x: 0.70, y: 0.45, w: 0.20, h: 0.03),
            TextLine("Bring cash", x: 0.70, y: 0.50, w: 0.10, h: 0.03),
        ])
        XCTAssertEqual(b.first?.kind, .phone)
        XCTAssertEqual(b.first?.english, "Lucia\nMeet me at the diner\nBring cash")
    }

    func testBookPage() {
        let text = [
            "The history of Leonida begins long before the",
            "first settlers arrived on its swampy shores. For",
            "centuries the land belonged to those who could",
            "survive the heat, the storms and each other.",
        ]
        let b = Classifier.classify(text.enumerated().map { TextLine($1, x: 0.25, y: 0.25 + Double($0) * 0.05, w: 0.5, h: 0.035) })
        XCTAssertEqual(b.first?.kind, .book)
        XCTAssertTrue(b.first!.english.hasPrefix("The history of Leonida begins long before the first settlers"))
    }

    func testMenu() {
        let b = Classifier.classify(["Resume", "Map", "Settings", "Quit Game"].enumerated().map {
            TextLine($1, x: 0.45, y: 0.3 + Double($0) * 0.06, w: 0.12, h: 0.035)
        })
        XCTAssertEqual(b.first?.kind, .menu)
    }

    func testHudJunkIgnored() {
        let b = Classifier.classify([
            TextLine("$12,450", x: 0.85, y: 0.05, w: 0.1, h: 0.03),
            TextLine("|||", x: 0.1, y: 0.9, w: 0.05, h: 0.03),
            TextLine("MAP", x: 0.85, y: 0.6, w: 0.05, h: 0.03),
        ])
        XCTAssertTrue(b.isEmpty, "\(b)")
    }

    func testSubtitleAndPhoneSeparate() {
        let b = Classifier.classify([
            line("Lucia: Check your phone.", cx: 0.5, y: 0.85),
            TextLine("Unknown number", x: 0.72, y: 0.35, w: 0.16, h: 0.03),
            TextLine("I know what you did", x: 0.72, y: 0.40, w: 0.19, h: 0.03),
        ])
        XCTAssertEqual(Set(b.map { $0.kind }), [.dialogue, .phone])
    }

    func testStabilizerNeedsTwoFramesAndSkipsRepeats() {
        let s = Stabilizer()
        let frame = Classifier.classify([line("Lucia: We gotta move.", cx: 0.5, y: 0.85)])
        XCTAssertTrue(s.accept(frame).isEmpty)        // first sight: wait
        XCTAssertEqual(s.accept(frame).count, 1)      // same twice: send
        XCTAssertTrue(s.accept(frame).isEmpty)        // still on screen: don't resend
        let next = Classifier.classify([line("Jason: Right behind you.", cx: 0.5, y: 0.85)])
        XCTAssertTrue(s.accept(next).isEmpty)
        XCTAssertEqual(s.accept(next).first?.utterances.first?.speaker, "Jason")
    }

    func testSlang() {
        XCTAssertEqual(Slang.plain("I got eyes on him, move your ass!"), "I can see him, hurry up!")
        XCTAssertEqual(Slang.plain("We gotta bounce, bro"), "We have to bounce, man")
    }

    func testSimilarity() {
        XCTAssertEqual(similarity("Hello there", "hello, there!"), 1)
        XCTAssertLessThan(similarity("Go to the docks", "Lose the cops"), 0.6)
    }
}
