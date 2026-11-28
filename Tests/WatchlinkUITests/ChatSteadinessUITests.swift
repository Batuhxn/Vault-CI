import XCTest

/// Measures how the transcript moves while the keyboard opens, messages are sent
/// and the keyboard closes. A steady screen moves one way and stops; a jittery one
/// goes back on itself ("backtrack"). Results go to the log as `STEADY` lines so
/// CI runs can be compared; only a clearly visible jitter fails the test.
final class ChatSteadinessUITests: XCTestCase {
    private var app: XCUIApplication!
    private static let visibleJitter: CGFloat = 24

    func testTranscriptMovesOneWay() {
        app = XCUIApplication()
        app.launchArguments = ["-WLDemo", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launch()
        _ = app.staticTexts["Bu hafta"].waitForExistence(timeout: 15)
        app.tabBars.buttons["Sohbet"].tap()
        sleep(2)

        let reference = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "gerginim")).firstMatch
        guard reference.waitForExistence(timeout: 5) else { return XCTFail("no reference bubble") }
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        guard field.waitForExistence(timeout: 3) else { return XCTFail("no composer") }

        var worst: CGFloat = 0
        field.tap()
        worst = max(worst, measure("keyboard-open", reference))

        for (index, text) in ["Birinci deneme", "İkinci deneme biraz daha uzun bir mesaj olsun", "Üç"].enumerated() {
            field.typeText(text)
            _ = app.buttons["Gönder"].firstMatch.tap()
            worst = max(worst, measure("send-\(index + 1)", reference))
        }

        app.swipeDown()
        worst = max(worst, measure("keyboard-close", reference))

        print("STEADY worst=\(Int(worst.rounded()))")
        XCTAssertLessThan(worst, Self.visibleJitter, "the transcript jumped back and forth")
    }

    /// Samples the element's top edge for a while; returns the backtrack in points.
    private func measure(_ phase: String, _ element: XCUIElement, seconds: TimeInterval = 1.6) -> CGFloat {
        var samples: [CGFloat] = []
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if element.exists { samples.append(element.frame.minY) }
        }
        guard let first = samples.first, let last = samples.last else {
            print("STEADY \(phase) no-samples")
            return 0
        }
        let net = last - first
        var backtrack: CGFloat = 0
        for (a, b) in zip(samples, samples.dropFirst()) {
            let step = b - a
            guard abs(step) >= 1 else { continue }
            // Movement against the overall direction (or any movement when it ends where it began).
            if abs(net) < 1 || (step > 0) != (net > 0) { backtrack += abs(step) }
        }
        if abs(net) < 1 { backtrack /= 2 }
        let path = samples.map { String(Int($0.rounded())) }.joined(separator: " ")
        print("STEADY \(phase) n=\(samples.count) net=\(Int(net.rounded())) backtrack=\(Int(backtrack.rounded())) y=[\(path)]")
        return backtrack
    }
}
