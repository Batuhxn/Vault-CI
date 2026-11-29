import XCTest
@testable import Vault_App

final class ClassFeedTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    /// Monday 30 November 2026 at hh:mm, Istanbul.
    private func monday(_ hour: Int, _ minute: Int = 0, plusDays: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 30 + plusDays, hour: hour, minute: minute))!
    }

    private func item(_ code: String, _ from: Date, minutes: Int = 110) -> FeedClass {
        FeedClass(code: code, name: code, room: "", start: from, end: from.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    func testAppGroupMatchesTheKeychainGroup() {
        XCTAssertEqual(ClassFeed.appGroup, SharedPairKey.accessGroup)
    }

    func testMoments() {
        let first = item("EE 204", monday(9))
        let second = item("EE 303", monday(13))
        let tomorrow = item("MATH 211", monday(10, plusDays: 1))
        let classes = [tomorrow, second, first]

        XCTAssertEqual(ClassFeed.moment(at: monday(8), in: classes, calendar: calendar), .upcoming(first, since: nil))
        XCTAssertEqual(ClassFeed.moment(at: monday(10), in: classes, calendar: calendar), .ongoing(first, next: second))
        // Between classes the ring starts where the previous class ended.
        XCTAssertEqual(ClassFeed.moment(at: monday(11, 30), in: classes, calendar: calendar), .upcoming(second, since: first.end))
        // The last class of the day has no "next" (tomorrow's isn't today).
        XCTAssertEqual(ClassFeed.moment(at: monday(14), in: classes, calendar: calendar), .ongoing(second, next: nil))
        XCTAssertEqual(ClassFeed.moment(at: monday(20), in: classes, calendar: calendar), .upcoming(tomorrow, since: nil))
        XCTAssertEqual(ClassFeed.moment(at: monday(13, plusDays: 1), in: classes, calendar: calendar), .none)
    }

    func testTimelineChangesAtStartsEndsAndMidnights() {
        let now = monday(8)
        let first = item("EE 204", monday(9))
        let dates = ClassFeed.timeline(from: now, classes: [first], calendar: calendar)
        XCTAssertEqual(dates.first, now)
        XCTAssertTrue(dates.contains(first.start))
        XCTAssertTrue(dates.contains(first.end))
        XCTAssertTrue(dates.contains(monday(0, plusDays: 1)))
        XCTAssertEqual(dates, dates.sorted())
    }

    func testDayLabels() {
        let now = monday(8)
        XCTAssertEqual(ClassFeed.dayLabel(monday(15), now: now, calendar: calendar), "Bugün")
        XCTAssertEqual(ClassFeed.dayLabel(monday(9, plusDays: 1), now: now, calendar: calendar), "Yarın")
        XCTAssertEqual(ClassFeed.dayLabel(monday(9, plusDays: 2), now: now, calendar: calendar), "Çarşamba")
        XCTAssertEqual(ClassFeed.clock(monday(9, 5), calendar: calendar), "09:05")
    }

    @MainActor func testFeedLeavesOutCancelledAndExemptClasses() {
        // Uses the device calendar, like the app.
        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 7))! // a Monday
        let course = Course(code: "EE 204", name: "Elektronik", sessions: [ClassSession(weekday: 2, start: 9 * 60, end: 11 * 60, room: "Z-12")])
        let all = Timetable.feed(of: [course], marks: [:], now: now)
        XCTAssertEqual(all.count, 4) // four Mondays in four weeks
        XCTAssertEqual(all.first?.room, "Z-12")

        let firstKey = Timetable.key(day: now, code: "EE 204", start: 9 * 60)
        XCTAssertEqual(Timetable.feed(of: [course], marks: [firstKey: .cancelled], now: now).count, 3)
        XCTAssertEqual(Timetable.feed(of: [course], marks: [firstKey: .exempt], now: now).count, 3)
        // Saying "Gitmiyorum" doesn't hide it: the class still happens.
        XCTAssertEqual(Timetable.feed(of: [course], marks: [firstKey: .absent], now: now).count, 4)
    }
}
