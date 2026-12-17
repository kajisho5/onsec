import Foundation

// ウィジェットの時計の計算。ウィジェットは 1 秒ごとに描き直せないので、iOS が自分で進めるタイマーの文字
// （起点からの経過を「時:分:秒」で出す文字）を使う。ここでは「いつ・どの起点で・何を前に付けて」出すかを決める。
//
// タイマーの文字は、経過が 1 時間以上なら「20:06:37」、1 時間未満なら「6:37」「10:37」と出る。
// 24時間表示の 0 時台は「0:0」「0:」を前に付けて「0:06:37」にそろえる。

public enum WidgetClock {
    /// これより長く合わせ直していないと「未同期」と出す
    public static let staleAfterMs: Double = 6 * 3_600_000

    /// 予定表の 1 項目。時刻はどれも本当の時刻（UNIX ms）。端末の時計に直すのは呼ぶ側
    public struct Entry: Equatable, Sendable {
        /// この項目に切り替わる時刻
        public var startMs: Double
        /// タイマーの文字の起点
        public var anchorMs: Double
        /// タイマーの文字の前に付ける文字（24時間表示の 0 時台だけ）
        public var prefix: String
        /// 12時間表示の午前・午後（"AM" / "PM"。24時間表示では空）
        public var period: String
        /// 長く合わせ直していないか
        public var stale: Bool
    }

    /// now から hours 時間ぶんの項目を作る。offsetSeconds は、その時刻での地域の UTC との差（秒）
    public static func entries(
        nowMs: Double, syncedAtMs: Double?, hour12: Bool, hours: Int = 26,
        offsetSeconds: (Double) -> Int
    ) -> [Entry] {
        let hourMs = 3_600_000.0
        func hourStart(_ t: Double) -> Double {
            let off = Double(offsetSeconds(t)) * 1000
            return (((t + off) / hourMs).rounded(.down)) * hourMs - off
        }
        func localHour(_ t: Double) -> Int {
            let off = Double(offsetSeconds(t)) * 1000
            let h = Int(((t + off) / hourMs).rounded(.down)) % 24
            return h < 0 ? h + 24 : h
        }
        var cuts: [Double] = [nowMs]
        var hs = hourStart(nowMs)
        for i in 0...hours {
            if i > 0 { cuts.append(hs) }
            // 24時間表示の 0 時 10 分で、前に付ける文字が変わる
            if !hour12, localHour(hs) == 0 { cuts.append(hs + 600_000) }
            hs = hourStart(hs + hourMs + 1)
        }
        if let s = syncedAtMs { cuts.append(s + staleAfterMs) }
        let end = nowMs + Double(hours) * hourMs
        let sorted = Array(Set(cuts.filter { $0 >= nowMs && $0 <= end })).sorted()
        return sorted.map { t in
            let start = hourStart(t)
            let h = localHour(t)
            let minute = Int((t - start) / 60_000)
            let stale = syncedAtMs.map { t - $0 >= staleAfterMs } ?? true
            if hour12 {
                let h12 = h % 12 == 0 ? 12 : h % 12
                return Entry(startMs: t, anchorMs: start - Double(h12) * hourMs, prefix: "", period: h < 12 ? "AM" : "PM", stale: stale)
            }
            let prefix = h == 0 ? (minute < 10 ? "0:0" : "0:") : ""
            return Entry(startMs: t, anchorMs: start - Double(h) * hourMs, prefix: prefix, period: "", stale: stale)
        }
    }
}
