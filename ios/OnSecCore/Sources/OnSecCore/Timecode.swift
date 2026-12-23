import Foundation

/// タイムコードのフレームレート。時刻（その日の 0 時からの経過）を SMPTE の 時:分:秒:フレーム に直すために使う。
/// 23.98 と 29.97 のノンドロップは入れない：1 日で約 86 秒も実時刻から遅れ、時計としては誤った時刻になるため
public enum TimecodeRate: String, CaseIterable, Sendable {
    case df2997 = "29.97df", df5994 = "59.94df", f24 = "24", f25 = "25", f30 = "30", f50 = "50", f60 = "60"

    /// 番号の付け方の上でのフレーム数（1 秒あたり）
    public var nominal: Int {
        switch self {
        case .df2997, .f30: 30
        case .df5994, .f60: 60
        case .f24: 24
        case .f25: 25
        case .f50: 50
        }
    }

    public var dropFrame: Bool { self == .df2997 || self == .df5994 }
    /// 実際の 1 秒あたりのフレーム数
    public var fps: Double { dropFrame ? Double(nominal) * 1000 / 1001 : Double(nominal) }
    /// 分の頭で飛ばす番号の数（10 分ごとの分では飛ばさない）
    var drop: Int { dropFrame ? nominal / 15 : 0 }

    public var label: String {
        switch self {
        case .df2997: "29.97 DF"
        case .df5994: "59.94 DF"
        default: rawValue
        }
    }

    /// 映像のフレームレートとしての名前（リップシンクの換算に使う）
    public var videoLabel: String { (dropFrame ? String(format: "%.2f", fps) : rawValue) + "p" }
}

/// SMPTE のタイムコード
public struct Timecode: Equatable, Sendable {
    public var h: Int, m: Int, s: Int, f: Int

    /// その日の 0 時からの経過（ミリ秒）にあたるフレームが、0 時から何枚目か
    public static func frameIndex(msOfDay: Double, rate: TimecodeRate) -> Int {
        // 足している小さな値は、ちょうどフレームの頭の時刻が計算の誤差で 1 つ前に落ちるのを防ぐ
        let n = Int((max(0, msOfDay) * rate.fps / 1000 + 1e-6).rounded(.down))
        let perDay = rate.nominal * 86_400 - rate.drop * (1440 - 144)
        return min(n, perDay - 1)
    }

    /// index 枚目のフレームが始まる時刻（その日の 0 時からのミリ秒）
    public static func startMs(index: Int, rate: TimecodeRate) -> Double { Double(index) * 1000 / rate.fps }

    public init(index: Int, rate: TimecodeRate) {
        let nominal = rate.nominal, drop = rate.drop
        var n = index
        if drop > 0 {
            let perMinute = nominal * 60 - drop, per10 = perMinute * 10 + drop
            let tens = n / per10, rest = n % per10
            n += 9 * drop * tens
            if rest >= nominal * 60 { n += drop * ((rest - nominal * 60) / perMinute + 1) }
        }
        f = n % nominal
        s = n / nominal % 60
        m = n / nominal / 60 % 60
        h = n / nominal / 3600
    }

    public init(msOfDay: Double, rate: TimecodeRate) {
        self.init(index: Self.frameIndex(msOfDay: msOfDay, rate: rate), rate: rate)
    }

    /// 壁の時刻（夏時間の切り替えも済んだもの）と秒の下の ms から、その日の 0 時からの経過
    public static func msOfDay(_ p: TimeParts, ms: Double) -> Double {
        Double(p.h * 3600 + p.mi * 60 + p.s) * 1000 + ms
    }
}
