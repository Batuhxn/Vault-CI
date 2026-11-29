import XCTest

/// Walks the app in demo mode and photographs every screen and state, so the
/// UI can be reviewed without a phone in hand. Screenshots are kept as
/// attachments in the result bundle; CI exports them as an artifact.
///
/// The tour never fails on cosmetic things: missing elements are recorded and
/// the walk goes on, so one run shows as much as possible.
final class TourUITests: XCTestCase {
    private var app: XCUIApplication!
    private var step = 0

    override func setUp() {
        continueAfterFailure = true
    }

    func testTourDefaultText() { tour(extraArguments: [], prefix: "std") }

    /// Görünüm → Koyu (the stored setting, given on the command line).
    func testTourDark() { tour(extraArguments: ["-wl.appearance", "dark"], prefix: "dark") }

    func testTourLargeText() {
        tour(extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"], prefix: "xl")
    }

    /// Sonraki ders widget: its pictures at real size (the simulator can't show a lock screen).
    func testWidgetGallery() {
        app = XCUIApplication()
        app.launchArguments = ["-WLDemo", "-WLWidgets", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launch()
        step = 0
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "EE 204")).firstMatch
            .waitForExistence(timeout: 15))
        sleep(1)
        shot("widget", "lock")
        app.swipeUp()
        sleep(1)
        shot("widget", "home")
        app.swipeUp()
        sleep(1)
        shot("widget", "home-dark")
    }

    private func tour(extraArguments: [String], prefix: String) {
        app = XCUIApplication()
        app.launchArguments = ["-WLDemo", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"] + extraArguments
        app.launch()
        step = 0

        // Home
        _ = app.staticTexts["Bu hafta"].waitForExistence(timeout: 15)
        sleep(1)
        shot(prefix, "home")
        app.swipeUp()
        shot(prefix, "home-scrolled")
        app.swipeDown()

        // The whole week
        if tapIfExists(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tüm hafta")).firstMatch) {
            sleep(1)
            shot(prefix, "agenda-week")
            _ = tapIfExists(app.buttons["Bitti"])
            sleep(1)
        }

        // Agenda settings sheet
        if tapIfExists(app.buttons["Takvim paylaşımı"]) {
            sleep(1)
            shot(prefix, "agenda-sheet")
            _ = tapIfExists(app.buttons["Bitti"])
            sleep(1)
        }

        // Chat
        _ = tapIfExists(app.tabBars.buttons["Sohbet"])
        sleep(2)
        shot(prefix, "chat")

        // Long-press menu on her message
        let nervous = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "gerginim")).firstMatch
        if nervous.waitForExistence(timeout: 5) {
            nervous.press(forDuration: 1.0)
            sleep(1)
            shot(prefix, "menu")
            if !tapIfExists(app.buttons["Yanıtla"]) { app.tap() }
            sleep(1)
            shot(prefix, "reply-bar")
        }

        // Type and send
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        if field.waitForExistence(timeout: 3) {
            field.tap()
            field.typeText("Kahve molası verdim, sen nasılsın?")
            shot(prefix, "composing")
            _ = tapIfExists(app.buttons["Gönder"])
            sleep(2)
            shot(prefix, "sent")
        }

        // Voice: hold the mic for a moment, then release (sends)
        let mic = app.buttons["Sesli mesaj kaydet"].exists ? app.buttons["Sesli mesaj kaydet"] : app.otherElements["Sesli mesaj kaydet"]
        if mic.waitForExistence(timeout: 3) {
            app.swipeDown() // keyboard away
            mic.press(forDuration: 2.5)
            sleep(2)
            shot(prefix, "voice-sent")
        }

        // Camera (the simulator has none: shows the "no camera" state)
        if tapIfExists(app.buttons["Fotoğraf çek"]) {
            sleep(2)
            shot(prefix, "camera")
            _ = tapIfExists(app.buttons["Kapat"])
            sleep(1)
        }

        // Edit my last message, then delete it for both
        let coffee = NSPredicate(format: "label CONTAINS %@", "Kahve molası")
        let mine = app.staticTexts.containing(coffee).firstMatch
        if mine.waitForExistence(timeout: 3) {
            mine.press(forDuration: 1.0)
            sleep(1)
            if tapIfExists(app.buttons["Düzenle"]) {
                sleep(1)
                let editField = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
                editField.typeText(" ☕️")
                shot(prefix, "editing")
                _ = tapIfExists(app.buttons["Gönder"])
                sleep(2)
                shot(prefix, "edited")
            } else {
                app.tap()
            }
            let edited = app.staticTexts.containing(coffee).firstMatch
            if edited.waitForExistence(timeout: 3) {
                edited.press(forDuration: 1.0)
                sleep(1)
                if tapIfExists(app.buttons["Sil"]) {
                    sleep(1)
                    _ = tapIfExists(app.buttons["Herkesten sil"])
                    sleep(2)
                    shot(prefix, "deleted")
                } else {
                    app.tap()
                }
            }
        }

        // Older messages, photo viewer
        app.swipeDown()
        app.swipeDown()
        sleep(1)
        shot(prefix, "chat-top")
        let photo = app.descendants(matching: .any)["Fotoğraf"].firstMatch
        if photo.exists && photo.isHittable {
            photo.tap()
            sleep(1)
            shot(prefix, "photo-viewer")
            _ = tapIfExists(app.buttons["Kapat"])
            sleep(1)
        }

        // Us (first close a message menu a stray long press may have opened)
        dismissMessageMenu()
        _ = tapIfExists(app.tabBars.buttons["Biz"])
        sleep(2)
        if !app.buttons["Mail Özeti"].exists {
            dismissMessageMenu()
            _ = tapIfExists(app.tabBars.buttons["Biz"])
            sleep(2)
        }
        shot(prefix, "us")
        let openedMailDigest = tapIfExists(app.buttons["Mail Özeti"], timeout: 5)
        XCTAssertTrue(openedMailDigest)
        if openedMailDigest {
            let preview = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Cuma 14.00")).firstMatch
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            shot(prefix, "mail-digest")
            app.swipeUp()
            shot(prefix, "mail-rules")
            XCTAssertTrue(tapIfExists(app.buttons["Bitti"]))
        }
        // Timetable: imported from the SIS PDF fixture by the real reader.
        let openedTimetable = tapIfExists(app.buttons["Ders Programı"], timeout: 10)
        XCTAssertTrue(openedTimetable)
        if openedTimetable {
            // The first course of the list (lower rows may not be drawn yet at large text sizes).
            XCTAssertTrue(app.staticTexts["AI 233"].firstMatch.waitForExistence(timeout: 5), "fixture PDF not parsed")
            shot(prefix, "timetable")
            app.swipeUp()
            shot(prefix, "timetable-week")
            app.swipeDown()
            app.swipeDown()
            let course = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "EE 303")).firstMatch
            if tapIfExists(course, timeout: 5) {
                sleep(1)
                shot(prefix, "course")
                app.swipeUp()
                shot(prefix, "course-history")
                _ = tapIfExists(app.navigationBars.buttons.element(boundBy: 0))
                sleep(1)
            }
            XCTAssertTrue(tapIfExists(app.buttons["Bitti"]))
        }
        app.swipeUp()
        shot(prefix, "us-2")
        app.swipeUp()
        shot(prefix, "us-3")

        // Settings: hidden notices, and the developer's own notice screen (demo lets it show).
        let devRow = app.buttons["Geliştirici bildirimi"]
        for _ in 0..<4 where !(devRow.exists && devRow.isHittable) { app.swipeUp() }
        shot(prefix, "settings")
        if tapIfExists(devRow, timeout: 5) {
            sleep(1)
            shot(prefix, "dev-notice")
            _ = tapIfExists(app.buttons["Bitti"])
            sleep(1)
        }

        // The welcome, replayed from Biz; the demo partner left a note for its last page.
        let replay = app.buttons["Tanıtımı yeniden göster"]
        for _ in 0..<6 where !(replay.exists && replay.isHittable) { app.swipeUp() }
        let replayed = tapIfExists(replay, timeout: 5)
        XCTAssertTrue(replayed)
        if replayed {
            sleep(1)
            shot(prefix, "welcome-1")
            for page in 2...6 {
                XCTAssertTrue(tapIfExists(app.buttons["Devam"], timeout: 5))
                sleep(1)
                shot(prefix, "welcome-\(page)")
            }
            XCTAssertTrue(tapIfExists(app.buttons["Notu aç"], timeout: 5))
            sleep(2)
            shot(prefix, "letter")
            XCTAssertTrue(tapIfExists(app.buttons["Kapat"], timeout: 5))
            sleep(1)
        }

        // Back home after activity
        _ = tapIfExists(app.tabBars.buttons["Ana Sayfa"])
        sleep(1)
        shot(prefix, "home-after")
    }

    /// A long press during the chat steps can leave a message menu open (it is a
    /// menu, not buttons, in some layouts): tap above it to close it.
    private func dismissMessageMenu() {
        for _ in 0..<2 {
            let copy = app.descendants(matching: .any)["Kopyala"].firstMatch
            guard copy.exists else { return }
            // Tap the dimmed background on the side away from the menu.
            let menuLow = copy.frame.midY > app.frame.midY
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: menuLow ? 0.08 : 0.94)).tap()
            sleep(1)
        }
    }

    @discardableResult
    private func tapIfExists(_ element: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        guard element.waitForExistence(timeout: timeout), element.isHittable else { return false }
        element.tap()
        return true
    }

    private func shot(_ prefix: String, _ name: String) {
        step += 1
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = String(format: "%@-%02d-%@", prefix, step, name)
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
