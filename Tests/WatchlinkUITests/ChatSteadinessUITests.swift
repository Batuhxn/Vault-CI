import XCTest

/// Drives the chat through the moments that used to make the transcript jitter:
/// keyboard opening, sends (with the demo partner typing back), keyboard closing.
/// CI records the simulator screen while this runs; `STEADY mark` lines carry
/// wall-clock times so the video can be cut per phase and the motion measured.
final class ChatSteadinessUITests: XCTestCase {
    func testChatMoments() {
        let app = XCUIApplication()
        app.launchArguments = ["-WLDemo", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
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

        mark("keyboard-close")
        app.swipeDown()
        sleep(3)
        mark("end")
    }

    private func mark(_ phase: String) {
        print(String(format: "STEADY mark %@ %.3f", phase, Date().timeIntervalSince1970))
    }
}
