import Foundation
import Testing
@testable import OnSecCore

// Web の web/src/clock/format.test.ts と同じ値で確かめる

private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Double) -> Double {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let date = cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: 0))!
    return (date.timeIntervalSince1970 + s) * 1000
}

private func hms(_ p: TimeParts) -> String { TimeFormat.timeLabel(p, .h24) }
private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

@Suite struct ZonedTests {
    @Test func 日本時間はUTCから9時間進める() {
        let p = TimeFormat.zoned(utc(2026, 12, 12, 15, 30, 5), tokyo)
        #expect(hms(p) == "00:30:05")
        #expect(TimeFormat.dateLabel(p, japanese: true) == "2026年12月13日（日）")
        #expect(TimeFormat.dateLabel(p, japanese: false) == "Sun, Dec 13, 2026")
    }

    @Test func ミリ秒は切り捨てて秒が早く変わらない() {
        #expect(hms(TimeFormat.zoned(utc(2026, 1, 1, 0, 0, 0.9999), tokyo)) == "09:00:00")
    }

    @Test func ほかの地域は夏時間も地域の決まりどおり() {
        let ny = TimeZone(identifier: "America/New_York")!
        #expect(hms(TimeFormat.zoned(utc(2026, 12, 12, 15, 30, 5), ny)) == "10:30:05")
        #expect(hms(TimeFormat.zoned(utc(2026, 7, 1, 15, 30, 5), ny)) == "11:30:05")
        let la = TimeFormat.zoned(utc(2026, 12, 13, 3, 0, 0), TimeZone(identifier: "America/Los_Angeles")!)
        #expect(la.d == 12 && la.wd == 6 && la.h == 19)
        #expect(hms(TimeFormat.zoned(utc(2026, 12, 12, 15, 30, 5), TimeZone(identifier: "UTC")!)) == "15:30:05")
    }
}

@Suite struct LabelTests {
    @Test func 誤差() {
        #expect(TimeFormat.errorLabel(0.2, japanese: true) == "±1 ms")
        #expect(TimeFormat.errorLabel(12.4, japanese: true) == "±12 ms")
        #expect(TimeFormat.errorLabel(1430, japanese: true) == "±1.4秒")
        #expect(TimeFormat.errorLabel(12.4, japanese: false) == "±12 ms")
    }

    @Test func 経過() {
        #expect(TimeFormat.sinceLabel(12 * 60_000 + 5000, japanese: true) == "12分")
        #expect(TimeFormat.sinceLabel(125 * 60_000, japanese: true) == "2時間5分")
        #expect(TimeFormat.sinceLabel(120 * 60_000, japanese: true) == "2時間")
        #expect(TimeFormat.sinceLabel(125 * 60_000, japanese: false) == "2 h 5 min")
    }

    @Test func 二十四時間はそのまま2桁() {
        #expect(TimeFormat.hourParts(7, .h24) == ("07", ""))
        #expect(TimeFormat.hourParts(19, .h24) == ("19", ""))
    }

    @Test func AMPMは午前0時が12AM正午が12PM() {
        #expect(TimeFormat.hourParts(0, .h12en) == ("12", "AM"))
        #expect(TimeFormat.hourParts(7, .h12en) == ("7", "AM"))
        #expect(TimeFormat.hourParts(12, .h12en) == ("12", "PM"))
        #expect(TimeFormat.hourParts(19, .h12en) == ("7", "PM"))
        #expect(TimeFormat.hourParts(23, .h12en) == ("11", "PM"))
    }

    @Test func 午前午後は午前0時が午前0正午が午後0() {
        #expect(TimeFormat.hourParts(0, .h12ja) == ("0", "午前"))
        #expect(TimeFormat.hourParts(11, .h12ja) == ("11", "午前"))
        #expect(TimeFormat.hourParts(12, .h12ja) == ("0", "午後"))
        #expect(TimeFormat.hourParts(19, .h12ja) == ("7", "午後"))
    }

    @Test func 小さな文字用の表し方() {
        let p = TimeParts(y: 2026, mo: 12, d: 13, wd: 0, h: 19, mi: 46, s: 5)
        #expect(TimeFormat.timeLabel(p, .h24) == "19:46:05")
        #expect(TimeFormat.timeLabel(p, .h12en) == "7:46:05 PM")
        #expect(TimeFormat.timeLabel(p, .h12ja) == "午後7:46:05")
    }

    @Test func 時計に並べる桁() {
        let p = TimeParts(y: 2026, mo: 12, d: 13, wd: 0, h: 7, mi: 5, s: 9)
        let d24 = TimeFormat.digits(p, .h24)
        #expect(String(d24.digits) == "070509" && d24.hourDigits == 2 && d24.period == "")
        let d12 = TimeFormat.digits(p, .h12en)
        #expect(String(d12.digits) == " 70509" && d12.hourDigits == 1 && d12.period == "AM")
    }

    @Test func 地域の呼び名() {
        let now = Date(timeIntervalSince1970: 1_765_600_000)
        #expect(Zone.label(tokyo, at: now, japanese: true) == "日本時間")
        #expect(Zone.label(TimeZone(identifier: "UTC")!, at: now, japanese: false) == "UTC")
        #expect(Zone.sanitize("Not/AZone") == "device")
        #expect(Zone.sanitize("America/New_York") == "America/New_York")
    }
}
