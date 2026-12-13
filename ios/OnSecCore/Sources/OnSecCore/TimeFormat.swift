import Foundation

// 時刻を、選んだ地域の年月日・時分秒に分け、画面の言葉にする。Web の web/src/clock/format.ts と同じ決まり。

/// 時刻の表し方。24時間、12時間（AM/PM）、12時間（午前/午後）
public enum HourFormat: String, CaseIterable, Sendable {
    case h24, h12en, h12ja

    public var label: String {
        switch self {
        case .h24: L("24時間", "24-hour")
        case .h12en: L("12時間（AM・PM）", "12-hour (AM/PM)")
        case .h12ja: L("12時間（午前・午後）", "12-hour (午前/午後)")
        }
    }
}

/// wd は曜日（0 が日曜）
public struct TimeParts: Equatable, Sendable {
    public var y: Int, mo: Int, d: Int, wd: Int, h: Int, mi: Int, s: Int

    public init(y: Int, mo: Int, d: Int, wd: Int, h: Int, mi: Int, s: Int) {
        self.y = y; self.mo = mo; self.d = d; self.wd = wd; self.h = h; self.mi = mi; self.s = s
    }
}

public enum TimeFormat {
    private static let weekJa = ["日", "月", "火", "水", "木", "金", "土"]
    private static let weekEn = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private static let monthEn = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// UNIX ms を、指定した地域の年月日・時分秒に分ける（夏時間も地域の決まりどおり）
    public static func zoned(_ unixMs: Double, _ zone: TimeZone) -> TimeParts {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let sec = (unixMs / 1000).rounded(.down)
        let c = cal.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: Date(timeIntervalSince1970: sec))
        return TimeParts(
            y: c.year ?? 0, mo: c.month ?? 1, d: c.day ?? 1, wd: (c.weekday ?? 1) - 1,
            h: c.hour ?? 0, mi: c.minute ?? 0, s: c.second ?? 0
        )
    }

    public static func pad2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    public static func dateLabel(_ p: TimeParts, japanese: Bool = Lang.ja) -> String {
        japanese
            ? "\(p.y)年\(p.mo)月\(p.d)日（\(weekJa[p.wd])）"
            : "\(weekEn[p.wd]), \(monthEn[p.mo - 1]) \(p.d), \(p.y)"
    }

    /// 誤差の表し方：1秒未満はミリ秒、それ以上は秒（小数1桁）
    public static func errorLabel(_ ms: Double, japanese: Bool = Lang.ja) -> String {
        if ms < 1000 { return "±\(max(1, Int(ms.rounded())))" + L("ミリ秒", " ms", japanese: japanese) }
        return "±" + String(format: "%.1f", ms / 1000) + L("秒", " s", japanese: japanese)
    }

    /// 経過時間の表し方
    public static func sinceLabel(_ ms: Double, japanese: Bool = Lang.ja) -> String {
        let m = Int((ms / 60_000).rounded(.down))
        if m < 60 { return L("\(m)分", "\(m) min", japanese: japanese) }
        let h = m / 60, r = m % 60
        return L("\(h)時間" + (r > 0 ? "\(r)分" : ""), "\(h) h" + (r > 0 ? " \(r) min" : ""), japanese: japanese)
    }

    /// 時の数字と、前に付ける AM/PM・午前/午後。
    /// - AM/PM：正午は 12 PM、午前0時は 12 AM（英語の慣習）
    /// - 午前/午後：正午は 午後0、午前0時は 午前0（日本の慣習。12 ではなく 0）
    /// 12時間表示では時の先頭の0をつけない。
    public static func hourParts(_ h: Int, _ f: HourFormat) -> (hour: String, period: String) {
        switch f {
        case .h24: return (pad2(h), "")
        case .h12en: return (String(h % 12 == 0 ? 12 : h % 12), h >= 12 ? "PM" : "AM")
        case .h12ja: return (String(h % 12), h >= 12 ? "午後" : "午前")
        }
    }

    /// 時:分:秒 を、選んだ表し方で（同期の時刻の表示など、小さな文字用）
    public static func timeLabel(_ p: TimeParts, _ f: HourFormat) -> String {
        let hp = hourParts(p.h, f)
        let t = "\(hp.hour):\(pad2(p.mi)):\(pad2(p.s))"
        if hp.period.isEmpty { return t }
        return f == .h12ja ? hp.period + t : "\(t) \(hp.period)"
    }

    /// 読み上げ用の時刻
    public static func spoken(_ p: TimeParts, _ f: HourFormat, japanese: Bool = Lang.ja) -> String {
        if f == .h24 {
            return L("\(p.h)時\(p.mi)分\(p.s)秒", "\(p.h):\(pad2(p.mi)):\(pad2(p.s))", japanese: japanese)
        }
        let h12 = Int(hourParts(p.h, f).hour) ?? 0
        let pm = p.h >= 12
        return L("\(pm ? "午後" : "午前")\(h12)時\(p.mi)分\(p.s)秒", "\(h12):\(pad2(p.mi)):\(pad2(p.s)) \(pm ? "PM" : "AM")", japanese: japanese)
    }

    /// 時計に並べる6桁（時は12時間表示で1桁のとき先頭を空白にする）と、AM/PM・午前/午後
    public static func digits(_ p: TimeParts, _ f: HourFormat) -> (digits: [Character], period: String, hourDigits: Int) {
        let hp = hourParts(p.h, f)
        let hour = hp.hour.count == 1 ? " " + hp.hour : hp.hour
        return (Array(hour + pad2(p.mi) + pad2(p.s)), hp.period, hp.hour.count)
    }
}
