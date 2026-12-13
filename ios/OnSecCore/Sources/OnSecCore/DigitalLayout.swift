// デジタルの数字の大きさ。Web の web/src/clock/clockView.ts の fit() と同じ計算。
// 横長は 時:分:秒 の1行を枠いっぱいに。縦長（高さが幅の 1.15倍より大きい）は、時:分を上に小さく、秒を下に大きく。

public struct DigitalLayout: Equatable, Sendable {
    /// 縦長の2段か
    public var portrait: Bool
    /// 秒の数字の大きさ（横長では全部の数字の大きさ）
    public var size: Double
    /// 時:分の数字の大きさ（横長では size と同じ）
    public var hmSize: Double
    /// 縦長の2段の間
    public var gap: Double

    /// 縦長とみなす高さと幅の比
    public static let portraitRatio = 1.15
    /// 縦長のとき、時:分の大きさは秒の 0.45倍まで
    public static let hmToSec = 0.45

    /// AM/PM・午前/午後の幅（数字の大きさに対する割合。文字は 0.3 倍で、数字との間を少しあける）
    public static func periodEm(_ f: HourFormat) -> Double {
        switch f {
        case .h24: 0
        case .h12en: 0.66
        case .h12ja: 0.86
        }
    }

    /// - rootWidth, rootHeight：時計の枠全体（余白を含む）
    /// - faceHeight：数字を置ける高さ（上の日付の行と下の同期の行を除いた高さ）
    /// - digitEm：数字1文字の幅（数字の大きさに対する割合）、sepEm：「:」の幅
    public static func fit(
        rootWidth: Double, rootHeight: Double, faceHeight: Double, digitEm d: Double, sepEm s: Double,
        hourFormat: HourFormat, hourDigits hd: Int, compact: Bool
    ) -> DigitalLayout? {
        let pe = periodEm(hourFormat)
        let portrait = rootHeight > rootWidth * portraitRatio
        let availH = faceHeight
        if portrait {
            let availW = rootWidth * 0.94
            guard availW > 0, availH > 0 else { return nil }
            var sec = availW / (2 * d)
            var hm = min(availW / (Double(2 + hd) * d + s + pe), sec * hmToSec)
            let gap = sec * 0.04
            let total = hm + gap + sec
            if total > availH * 0.98 {
                let k = availH * 0.98 / total
                sec *= k
                hm *= k
            }
            return DigitalLayout(portrait: true, size: max(8, sec.rounded(.down)), hmSize: max(8, hm.rounded(.down)), gap: gap.rounded(.down))
        }
        let availW = rootWidth * (compact ? 0.92 : 0.9)
        guard availW > 0, availH > 0 else { return nil }
        let size = max(8, min(availW / (d * Double(4 + hd) + s * 2 + pe), availH / 1.05).rounded(.down))
        return DigitalLayout(portrait: false, size: size, hmSize: size, gap: 0)
    }
}

/// 電池の残量。この割合以下で、充電していなければ、タップしなくても知らせる（Web の web/src/battery.ts と同じ）
public struct BatteryReading: Equatable, Sendable {
    public var level: Double
    public var charging: Bool

    public init(level: Double, charging: Bool) {
        self.level = level
        self.charging = charging
    }

    public static let lowLevel = 0.2
    public var isLow: Bool { !charging && level <= Self.lowLevel }
    public var percent: Int { Int((level * 100).rounded()) }
}
