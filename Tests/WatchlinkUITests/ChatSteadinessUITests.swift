import XCTest

/// Drives the chat through the moments that used to make the transcript jitter:
/// keyboard opening, sends (with the demo partner typing back), keyboard closing.
/// CI records the simulator screen while this runs; `STEADY mark` lines carry
/// wall-clock times so the video can be cut per phase and the motion measured.
final class ChatSteadinessUITests: XCTestCase {
    func testChatMoments() { run(variant: "plain", extra: []) }

    private var variant = ""

    private func run(variant: String, extra: [String]) {
        self.variant = variant
        let app = XCUIApplication()
        app.launchArguments = ["-WLDemo", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"] + extra
        app.launch()
        _ = app.staticTexts["Bu hafta"].waitForExistence(timeout: 15)
        app.tabBars.buttons["Sohbet"].tap()
        sleep(3)

        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        guard field.waitForExistence(timeout: 3) else { return XCTFail("no composer") }

        mark("keyboard-open")
        field.tap()
        sleep(3)

        for (index, text) in ["Birinci deneme", "İkinci deneme biraz daha uzun bir mesaj olsun", "Üç"].enumerated() {
            field.typeText(text)
            mark("send-\(index + 1)")
            app.buttons["Gönder"].firstMatch.tap()
            sleep(4)
        }

        // Swipe to reply from the empty space beside a short message of mine (WhatsApp-like).
        let short = app.staticTexts["Üç"].firstMatch
        if variant == "plain", short.waitForExistence(timeout: 3) {
            let row = short.frame
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.width * 0.25, dy: row.midY))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 140, dy: 0)))
            sleep(1)
            XCTAssertTrue(app.staticTexts["Kendine yanıt"].waitForExistence(timeout: 3),
                          "a swipe beside the bubble should start a reply")
            _ = app.buttons["Yanıtı iptal et"].firstMatch.tap()
            sleep(1)
        }

        mark("keyboard-close")
        app.swipeDown()
        sleep(3)
        mark("end")

        // Leaving with a swipe from the left edge goes back, and never starts a reply.
        let edgeStart = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 12, dy: app.frame.height * 0.5))
        edgeStart.press(forDuration: 0.05, thenDragTo: edgeStart.withOffset(CGVector(dx: 220, dy: 0)))
        sleep(2)
        XCTAssertFalse(app.staticTexts["Kendine yanıt"].exists, "an edge swipe started a reply")
        XCTAssertFalse(app.buttons["Yanıtı iptal et"].exists, "an edge swipe started a reply")
        XCTAssertTrue(app.staticTexts["Bu hafta"].waitForExistence(timeout: 3), "an edge swipe should go back to Home")
    }

    private func mark(_ phase: String) {
        print(String(format: "STEADY mark %@-%@ %.3f", variant, phase, Date().timeIntervalSince1970))
    }
}
