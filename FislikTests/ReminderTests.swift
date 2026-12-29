import XCTest
@testable import Fislik

@MainActor
final class ReminderTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date {
        Calendar.fislik.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testCoversTheLastThreeDaysOfThisAndTheNextMonths() {
        let reminders = LocalNotifier.monthEndReminders(now: date(2026, 12, 10, 9), sent: [])
        XCTAssertEqual(reminders.map(\.date), [
            date(2026, 12, 29, 18), date(2026, 12, 30, 18), date(2026, 12, 31, 18),
            date(2027, 1, 29, 18), date(2027, 1, 30, 18), date(2027, 1, 31, 18),
            date(2027, 2, 26, 18), date(2027, 2, 27, 18), date(2027, 2, 28, 18),
        ])
        XCTAssertEqual(Set(reminders.map(\.id)).count, 9)
    }

    func testSkipsHoursThatPassedAndMonthsAlreadySent() {
        let late = LocalNotifier.monthEndReminders(now: date(2026, 12, 30, 19), sent: [])
        XCTAssertEqual(late.first?.date, date(2026, 12, 31, 18))
        let sent = LocalNotifier.monthEndReminders(now: date(2026, 12, 10, 9), sent: [Period(year: 2026, month: 12)])
        XCTAssertEqual(sent.first?.period, Period(year: 2027, month: 1))
        XCTAssertEqual(sent.count, 6)
    }

    func testTappingTheReminderOpensThatMonth() {
        XCTAssertEqual(AppModel.link(forNotification: "month_end_reminder", payload: ["period": "2026-12"]), .month(Period(year: 2026, month: 12)))
    }
}
