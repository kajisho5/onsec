import Foundation

// 背景エフェクト20種の名前と性質（Web の web/src/effects/catalog.ts と同じ並び）。
// 描き方（シェーダー）は App/Effects/Effects.metal。index がシェーダーの番号になる。

public enum EffectGroup: String, CaseIterable, Sendable {
    case wave = "波", geometric = "幾何学", particle = "粒子", light = "光"

    public func label(japanese: Bool = Lang.ja) -> String {
        if japanese { return rawValue }
        switch self {
        case .wave: return "Waves"
        case .geometric: return "Geometric"
        case .particle: return "Particles"
        case .light: return "Light"
        }
    }
}

public struct EffectDef: Sendable, Equatable {
    public var id: String
    public var ja: String
    public var en: String
    public var group: EffectGroup
    /// 正しい秒に合わせて動く種類
    public var usesSecond: Bool
    /// 粒子の種類（点を描く）。そうでなければ全画面
    public var points: Bool
    /// シェーダーの中の番号
    public var index: Int

    public func name(japanese: Bool = Lang.ja) -> String { japanese ? ja : en }
}

extension EffectDef {
    public static let all: [EffectDef] = {
        let rows: [(String, String, String, EffectGroup, Bool, Bool)] = [
            ("ripple", "さざ波", "Ripples", .wave, false, false),
            ("swell", "うねり", "Swell", .wave, false, false),
            ("contour", "等高線", "Contours", .wave, false, false),
            ("aurora", "オーロラ", "Aurora", .wave, false, false),
            ("caustic", "水面のきらめき", "Caustics", .wave, false, false),
            ("moire", "格子のモアレ", "Moiré", .geometric, false, false),
            ("pulse", "秒の波紋", "Second Pulse", .geometric, true, false),
            ("hex", "六角形の呼吸", "Breathing Hexes", .geometric, false, false),
            ("voronoi", "細胞の漂い", "Drifting Cells", .geometric, false, false),
            ("scan", "走査線", "Scanlines", .geometric, true, false),
            ("radial", "分の放射線", "Minute Rays", .geometric, true, false),
            ("stripes", "斜めの縞", "Diagonal Stripes", .geometric, false, false),
            ("flow", "粒子の流れ", "Particle Flow", .particle, false, true),
            ("stars", "星空", "Starfield", .particle, false, true),
            ("galaxy", "渦巻き", "Galaxy", .particle, false, true),
            ("snow", "雪", "Snow", .particle, false, true),
            ("surface", "粒子の波面", "Particle Waves", .particle, false, true),
            ("attract", "秒の引力", "Second Gravity", .particle, true, true),
            ("gradient", "ゆらぐ光", "Shifting Light", .light, false, false),
            ("bokeh", "光の玉", "Bokeh", .light, false, false),
        ]
        return rows.enumerated().map { i, r in
            EffectDef(id: r.0, ja: r.1, en: r.2, group: r.3, usesSecond: r.4, points: r.5, index: i)
        }
    }()

    public static func find(_ id: String) -> EffectDef? { all.first { $0.id == id } }
}

/// 描くときに毎コマ変わる値（Web の renderer.ts の frame と同じ決め方）
public enum EffectClock {
    /// u_sec（秒の中の位置 0〜1）と u_min（分の中の位置 0〜1）。
    /// 正しい秒に合わせるなら正しい時刻から、合わせないなら経過秒 t から作る
    public static func secMin(epochMs: Double, t: Double, syncToSecond: Bool) -> (sec: Double, min: Double) {
        let ms = (epochMs.truncatingRemainder(dividingBy: 60000) + 60000).truncatingRemainder(dividingBy: 60000)
        if syncToSecond { return (ms.truncatingRemainder(dividingBy: 1000) / 1000, ms / 60000) }
        return (t.truncatingRemainder(dividingBy: 1), (t / 60).truncatingRemainder(dividingBy: 1))
    }

    /// 重いときに減らした後の粒子の数（Web の FrameLoop.checkLoad と同じ。5000 以下なら減らさない）
    public static func reducedParticles(_ n: Int) -> Int? {
        if n <= 5000 { return nil }
        return n > 20000 ? 20000 : 5000
    }

    /// これより描く間隔が長い状態が続いたら重いとみなす（45コマ／秒を下回る。省電力のときは 30 コマに合わせる）
    public static func slowLimitMs(lowPower: Bool) -> Double {
        lowPower ? 1000.0 / 30 + 22 - 1000.0 / 60 : 22
    }
}
