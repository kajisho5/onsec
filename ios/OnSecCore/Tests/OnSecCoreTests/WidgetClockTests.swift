import Foundation
import Testing
@testable import OnSecCore

@Suite struct WidgetClockTests {
    let jst: (Double) -> Int = { _ in 9 * 3600 }
    /// 2026-12-17 00:00:00 JST
    let midnight = 1_797_433_200_000.0
    let h = 3_600_000.0

    /// タイマーの文字が出すはずの表示（経過が 1 時間未満なら「分:秒」）
    func shown(_ e: WidgetClock.Entry, at t: Double) -> String {
        let s = Int((t - e.anchorMs) / 1000)
        let (hh, mm, ss) = (s / 3600, s / 60 % 60, s % 60)
        let two = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return e.prefix + (hh > 0 ? "\(hh):\(two(mm)):\(two(ss))" : "\(mm):\(two(ss))")
    }

    func entry(_ list: [WidgetClock.Entry], at t: Double) -> WidgetClock.Entry {
        list.last { $0.startMs <= t }!
    }

    @Test func 二十四時間表示で時分秒がそろう() {
        let now = midnight + 20 * h + 6 * 60_000 + 37_000
        let list = WidgetClock.entries(nowMs: now, syncedAtMs: now, hour12: false, offsetSeconds: jst)
        #expect(list.first?.startMs == now)
        #expect(shown(entry(list, at: now), at: now) == "20:06:37")
        // 日付をまたいだ 0 時台と 1 時
        let next = midnight + 24 * h
        #expect(shown(entry(list, at: next + 5_000), at: next + 5_000) == "0:00:05")
        #expect(shown(entry(list, at: next + 397_000), at: next + 397_000) == "0:06:37")
        #expect(shown(entry(list, at: next + 600_000), at: next + 600_000) == "0:10:00")
        #expect(shown(entry(list, at: next + 59 * 60_000 + 59_000), at: next + 59 * 60_000 + 59_000) == "0:59:59")
        #expect(shown(entry(list, at: next + h), at: next + h) == "1:00:00")
    }

    @Test func 十二時間表示は12時台と午前午後を出す() {
        let now = midnight + 11 * h + 59 * 60_000
        let list = WidgetClock.entries(nowMs: now, syncedAtMs: now, hour12: true, offsetSeconds: jst)
        #expect(shown(entry(list, at: now), at: now) == "11:59:00")
        #expect(entry(list, at: now).period == "AM")
        let noon = midnight + 12 * h
        #expect(shown(entry(list, at: noon + 1000), at: noon + 1000) == "12:00:01")
        #expect(entry(list, at: noon).period == "PM")
        #expect(shown(entry(list, at: noon + h), at: noon + h) == "1:00:00")
        let nextMidnight = midnight + 24 * h
        #expect(shown(entry(list, at: nextMidnight + 61_000), at: nextMidnight + 61_000) == "12:01:01")
        #expect(entry(list, at: nextMidnight).period == "AM")
    }

    @Test func 六時間たつと未同期になる() {
        let now = midnight + 8 * h + 123_000
        let list = WidgetClock.entries(nowMs: now, syncedAtMs: now - h, hour12: false, offsetSeconds: jst)
        #expect(entry(list, at: now).stale == false)
        let staleAt = now - h + WidgetClock.staleAfterMs
        #expect(list.contains { $0.startMs == staleAt })
        #expect(entry(list, at: staleAt - 1).stale == false)
        #expect(entry(list, at: staleAt).stale == true)
        #expect(shown(entry(list, at: staleAt), at: staleAt) == "13:02:03")
    }

    @Test func 一度も合わせていなければ最初から未同期() {
        let list = WidgetClock.entries(nowMs: midnight + h, syncedAtMs: nil, hour12: false, offsetSeconds: jst)
        let allStale = list.allSatisfy { $0.stale }
        #expect(allStale)
    }

    @Test func 三十分ずれた地域と夏時間の切り替わりでも合う() {
        // UTC+5:30
        let ist: (Double) -> Int = { _ in 19_800 }
        let t = midnight + 2 * h + 45 * 60_000 // 2026-12-16 23:15 IST
        let list = WidgetClock.entries(nowMs: t, syncedAtMs: t, hour12: false, offsetSeconds: ist)
        #expect(shown(entry(list, at: t), at: t) == "23:15:00")
        #expect(shown(entry(list, at: t + h), at: t + h) == "0:15:00")
        // 夏時間：change より前は UTC+1、あとは UTC+2（時計が 1 時間進む）
        let change = midnight + 10 * h // 01:00 UTC
        let dst: (Double) -> Int = { $0 < change ? 3600 : 7200 }
        let before = change - 60_000
        let l2 = WidgetClock.entries(nowMs: before, syncedAtMs: before, hour12: false, offsetSeconds: dst)
        #expect(shown(entry(l2, at: before), at: before) == "1:59:00")
        #expect(shown(entry(l2, at: change + 1000), at: change + 1000) == "3:00:01")
    }
}
