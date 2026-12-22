import Foundation

// 見た目の設定：型、初期値、保存の形、見分けやすさ（コントラスト比）。Web の web/src/appearance/appearance.ts と同じ決まり。
// 保存する JSON の形も Web と同じにする（キーの名前、値の形）。

public enum Background: Equatable, Sendable {
    case color(String)
    /// 背景の画像（アプリの中に保存したファイルの id）と、上に重ねる黒の濃さ（0〜0.8）
    case image(id: String, dim: Double)
}

public enum FontChoice: Equatable, Sendable {
    /// 同梱の書体（FontDef.all の id）
    case bundled(String)
    /// この端末に入っている書体（ファミリー名）
    case local(family: String)
    /// 読み込んだ書体ファイル（アプリの中に保存したファイルの id、書体の名前、一覧に出す名前）
    case file(fileId: String, family: String, label: String)
}

/// 背景エフェクトの種類（一覧は Web の effects/catalog.ts）
public enum EffectCatalog {
    public static let ids = [
        "ripple", "swell", "contour", "aurora", "caustic",
        "moire", "pulse", "hex", "voronoi", "scan", "radial", "stripes",
        "flow", "stars", "galaxy", "snow", "surface", "attract",
        "gradient", "bokeh",
    ]
    public static let particleCounts = [5000, 20000, 50000]
}

public struct EffectSettings: Equatable, Sendable {
    /// "none" か EffectCatalog.ids のどれか
    public var id: String
    /// 0〜1
    public var strength: Double
    /// 0.25〜2（1が標準）
    public var speed: Double
    /// nil は数字の色と同じ
    public var color: String?
    public var particles: Int
    /// 正しい秒に合わせて動かす（秒に関係する種類だけ効く）
    public var syncToSecond: Bool
    /// 30コマ／秒に抑える
    public var lowPower: Bool
    /// フロート表示の小窓にも出す
    public var inFloat: Bool

    public static let `default` = EffectSettings(
        id: "none", strength: 0.6, speed: 1, color: nil, particles: 20000, syncToSecond: true, lowPower: false, inFloat: false
    )

    func with(id: String, strength: Double? = nil, color: String?? = nil) -> EffectSettings {
        var e = self
        e.id = id
        if let strength { e.strength = strength }
        if let color { e.color = color }
        return e
    }
}

/// 数字の切り替わり方
public enum Transition: String, CaseIterable, Sendable {
    case instant, fade, slide, roll, blur

    public var label: String {
        switch self {
        case .instant: L("カット", "Instant")
        case .fade: L("クロスフェード", "Crossfade")
        case .slide: L("スライド", "Slide")
        case .roll: L("ロール", "Roll")
        case .blur: L("ブラー", "Blur")
        }
    }
}

public enum DisplayMode: String, Sendable { case digital, analog, studio }

/// スタジオ（デジタルのスタジオ時計）の見た目
public enum StudioFace: String, Sendable, CaseIterable {
    /// 60 点の輪、目盛りのバー、タイムコード
    case ring, bar, timecode
    /// LED の輪と 7 セグ、実時刻とタイムコード、正時までの残り、2 つの地域
    case led, dual, backtime, zones

    public var label: String {
        switch self {
        case .ring: L("リング", "Ring")
        case .bar: L("バー", "Bar")
        case .timecode: L("タイムコード", "Timecode")
        case .led: L("LEDスタジオ", "LED studio")
        case .dual: L("デュアル（時刻＋TC）", "Dual (clock + TC)")
        case .backtime: L("正時カウントダウン", "Countdown to the hour")
        case .zones: L("デュアルゾーン", "Dual zone")
        }
    }

    public var showsTimecode: Bool { self == .timecode || self == .dual }
    /// 秒以下の桁を選べるか
    public var hasFraction: Bool { self == .ring || self == .bar }
}
/// 秒針の動き：1秒ごと（正しい秒の瞬間に1目盛り）／なめらか
public enum SecondMotion: String, Sendable { case tick, sweep }

/// アナログの文字盤の一覧（AnalogFaceDefs.swift）
public enum AnalogFaces {
    public static let ids = AnalogFaceDef.all.map(\.id)
}

public struct Appearance: Equatable, Sendable {
    public var digit: String
    public var separator: String
    public var sub: String
    public var warn: String
    public var stop: String
    /// 画像のときも、読み込み中や画像の外側に使う
    public var bgColor: String
    public var background: Background
    public var font: FontChoice
    public var weight: Int
    public var effect: EffectSettings
    public var transition: Transition
    public var display: DisplayMode
    public var analogFace: String
    public var secondMotion: SecondMotion
    public var hourFormat: HourFormat
    /// スタジオの見た目
    public var studioFace: StudioFace = .ring
    /// スタジオで秒の下に出す桁：3（ミリ秒）、2（1/100秒）、0（出さない）
    public var msDigits: Int = 3
    /// スタジオのリングの動き：tick は 1 秒に 1 点ずつ増える（積算）、sweep は 1 秒で 1 周する
    public var ringMotion: SecondMotion = .tick
    /// タイムコードのフレームレート
    public var timecodeRate: TimecodeRate = .df2997

    public static let msDigitChoices = [3, 2, 0]

    public static let `default` = Appearance(
        digit: "#E8E6E1", separator: "#8A8D90", sub: "#8A8D90", warn: "#E0A82E", stop: "#E5484D",
        bgColor: "#0B0C0D", background: .color("#0B0C0D"), font: .bundled("Archivo"), weight: 700,
        effect: .default, transition: .slide, display: .digital, analogFace: "station", secondMotion: .tick, hourFormat: .h24
    )

    /// 数字の色（16進）が正しい形か
    public static func isHex(_ s: String) -> Bool {
        // 全角の英数字は通さない（isHexDigit は全角も真にするが、色に直すときは読めない）
        s.count == 7 && s.hasPrefix("#") && s.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// 背景の色（画像のときは bgColor）
    public var backgroundColor: String {
        if case .color(let c) = background { return c }
        return bgColor
    }

    /// スタジオの文字盤が毎コマ動くか
    public var studioMoves: Bool {
        studioFace.showsTimecode || (studioFace.hasFraction && msDigits > 0) || (studioFace == .ring && ringMotion == .sweep)
    }

    /// エフェクトの色（指定がなければ数字の色）
    public var effectColor: String { effect.color ?? digit }
}

// MARK: 保存の形（JSON）

extension Appearance {
    /// 保存されていた値を検証しながら読み戻す。壊れた所は初期値で埋める（Web の sanitize と同じ）
    public static func sanitize(_ raw: Any?) -> Appearance {
        let isObject = raw is [String: Any]
        let r = raw as? [String: Any] ?? [:]
        let d = Appearance.default
        func color(_ k: String, _ def: String) -> String {
            if let s = r[k] as? String, isHex(s) { return s }
            return def
        }
        var out = Appearance(
            digit: color("digit", d.digit),
            separator: color("separator", d.separator),
            sub: color("sub", d.sub),
            warn: color("warn", d.warn),
            stop: color("stop", d.stop),
            bgColor: color("bgColor", d.bgColor),
            background: d.background,
            font: d.font,
            weight: d.weight,
            effect: sanitizeEffect(r["effect"]),
            // この項目がない古い設定は、今までどおりの「瞬時」で読み込む
            transition: (r["transition"] as? String).flatMap(Transition.init(rawValue:)) ?? (isObject ? .instant : d.transition),
            display: (r["display"] as? String).flatMap(DisplayMode.init(rawValue:)) ?? .digital,
            analogFace: (r["analogFace"] as? String).flatMap { AnalogFaces.ids.contains($0) ? $0 : nil } ?? d.analogFace,
            secondMotion: (r["secondMotion"] as? String) == "sweep" ? .sweep : .tick,
            hourFormat: (r["hourFormat"] as? String).flatMap(HourFormat.init(rawValue:)) ?? d.hourFormat
        )
        if let w = number(r["weight"]), w >= 100, w <= 900 { out.weight = Int(w.rounded()) }
        if let f = (r["studioFace"] as? String).flatMap(StudioFace.init(rawValue:)) { out.studioFace = f }
        if let n = number(r["msDigits"]).flatMap({ Int(exactly: $0) }), msDigitChoices.contains(n) { out.msDigits = n }
        if r["ringMotion"] as? String == "sweep" { out.ringMotion = .sweep }
        if let t = (r["timecodeRate"] as? String).flatMap(TimecodeRate.init(rawValue:)) { out.timecodeRate = t }
        if let bg = r["background"] as? [String: Any] {
            if bg["kind"] as? String == "color", let c = bg["color"] as? String, isHex(c) {
                out.background = .color(c)
            } else if bg["kind"] as? String == "image", let id = bg["imageId"] as? String, let dim = number(bg["dim"]) {
                out.background = .image(id: id, dim: min(0.8, max(0, dim)))
            }
        }
        if let f = r["font"] as? [String: Any] {
            switch f["kind"] as? String {
            case "bundled":
                if let n = f["name"] as? String, FontDef.find(n) != nil { out.font = .bundled(n) }
            case "local":
                if let fam = f["family"] as? String, !fam.isEmpty { out.font = .local(family: fam) }
            case "file":
                if let id = f["fileId"] as? String, let fam = f["family"] as? String, let label = f["label"] as? String {
                    out.font = .file(fileId: id, family: fam, label: label)
                }
            default: break
            }
        }
        return out
    }

    /// JSON の文字列から読む。読めなければ nil
    public static func decode(_ json: Data) -> Appearance? {
        guard let obj = try? JSONSerialization.jsonObject(with: json) else { return nil }
        return sanitize(obj)
    }

    public func encode() -> Data {
        // 中身はこの型が作るものだけなので、JSON にできないことはない
        (try? JSONSerialization.data(withJSONObject: jsonObject, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    public var jsonObject: [String: Any] {
        let bg: [String: Any]
        switch background {
        case .color(let c): bg = ["kind": "color", "color": c]
        case .image(let id, let dim): bg = ["kind": "image", "imageId": id, "dim": dim]
        }
        let f: [String: Any] = switch font {
        case .bundled(let n): ["kind": "bundled", "name": n]
        case .local(let fam): ["kind": "local", "family": fam]
        case .file(let id, let fam, let label): ["kind": "file", "fileId": id, "family": fam, "label": label]
        }
        var fx: [String: Any] = [
            "id": effect.id, "strength": effect.strength, "speed": effect.speed, "particles": effect.particles,
            "syncToSecond": effect.syncToSecond, "lowPower": effect.lowPower, "inFloat": effect.inFloat,
        ]
        fx["color"] = effect.color ?? NSNull()
        return [
            "digit": digit, "separator": separator, "sub": sub, "warn": warn, "stop": stop, "bgColor": bgColor,
            "background": bg, "font": f, "weight": weight, "effect": fx, "transition": transition.rawValue,
            "display": display.rawValue, "analogFace": analogFace, "secondMotion": secondMotion.rawValue,
            "hourFormat": hourFormat.rawValue, "studioFace": studioFace.rawValue, "msDigits": msDigits,
            "ringMotion": ringMotion.rawValue, "timecodeRate": timecodeRate.rawValue,
        ]
    }

    private static func number(_ v: Any?) -> Double? {
        guard let v else { return nil }
        // JSON の true/false は数として扱わない。Apple の端末では JSON の数も true/false も NSNumber で届くので、型で見分ける
        #if canImport(Darwin)
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let d = n.doubleValue
        #else
        if v is Bool { return nil }
        let d: Double
        if let x = v as? Double { d = x } else if let x = v as? Int { d = Double(x) } else { return nil }
        #endif
        return d.isFinite ? d : nil
    }

    private static func bool(_ v: Any?) -> Bool? {
        if let b = v as? Bool { return b }
        return nil
    }

    private static func sanitizeEffect(_ raw: Any?) -> EffectSettings {
        let e = raw as? [String: Any] ?? [:]
        let d = EffectSettings.default
        func clamp(_ v: Any?, _ lo: Double, _ hi: Double, _ def: Double) -> Double {
            guard let x = number(v) else { return def }
            return min(hi, max(lo, x))
        }
        // Int に入らない大きな数（壊れた保存データ）で落ちないよう、範囲を確かめてから直す
        let particles = number(e["particles"]).flatMap { Int(exactly: $0.rounded(.towardZero)) }
        return EffectSettings(
            id: (e["id"] as? String).flatMap { EffectCatalog.ids.contains($0) ? $0 : nil } ?? "none",
            strength: clamp(e["strength"], 0, 1, d.strength),
            speed: clamp(e["speed"], 0.25, 2, d.speed),
            color: (e["color"] as? String).flatMap { isHex($0) ? $0 : nil },
            particles: particles.flatMap { EffectCatalog.particleCounts.contains($0) ? $0 : nil } ?? d.particles,
            syncToSecond: bool(e["syncToSecond"]) ?? d.syncToSecond,
            lowPower: bool(e["lowPower"]) ?? d.lowPower,
            inFloat: bool(e["inFloat"]) ?? d.inFloat
        )
    }
}

// MARK: テンプレートとの比べ方

extension Appearance {
    /// 切り替わり方と、端末に合わせたエフェクトの設定を除いて同じ見た目か（Web の sameLook と同じ）
    public func sameLook(_ b: Appearance) -> Bool {
        func fx(_ x: Appearance) -> String {
            x.effect.id == "none" ? "" : "\(x.effect.strength)/\(x.effect.color ?? "null")"
        }
        return digit == b.digit && separator == b.separator && sub == b.sub && warn == b.warn && stop == b.stop
            && bgColor == b.bgColor && background == b.background && font == b.font && weight == b.weight
            && effect.id == b.effect.id && fx(self) == fx(b)
    }

    /// テンプレートを当てた見た目。切り替わり方・表示の形・時刻の表し方と、
    /// 粒子の数・省電力などの端末に合わせた設定は今のままにする（Web の templateButton と同じ）
    public func applying(template t: Appearance) -> Appearance {
        var out = t
        out.transition = transition
        out.display = display
        out.analogFace = analogFace
        out.secondMotion = secondMotion
        out.hourFormat = hourFormat
        out.studioFace = studioFace
        out.msDigits = msDigits
        out.ringMotion = ringMotion
        out.timecodeRate = timecodeRate
        let fx = t.effect
        out.effect = fx.id == "none" ? effect.with(id: "none") : effect.with(id: fx.id, strength: fx.strength, color: .some(fx.color))
        out.effect.speed = fx.id == "none" ? effect.speed : fx.speed
        return out
    }
}

// MARK: 見分けやすさ（WCAG のコントラスト比）

public enum Contrast {
    /// これ未満なら「読みにくい」と知らせる
    public static let minimum = 4.5
    /// エフェクトがいちばん明るく光った所の明るさの値（Web の EFFECT_PEAK）
    public static let effectPeak = 0.5

    public static func rgb(_ hex: String) -> (Double, Double, Double) {
        guard Appearance.isHex(hex), let v = UInt32(hex.dropFirst(), radix: 16) else { return (0, 0, 0) }
        return (Double((v >> 16) & 0xFF), Double((v >> 8) & 0xFF), Double(v & 0xFF))
    }

    private static func channel(_ c: Double) -> Double {
        let x = c / 255
        return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
    }

    public static func luminance(_ c: (Double, Double, Double)) -> Double {
        0.2126 * channel(c.0) + 0.7152 * channel(c.1) + 0.0722 * channel(c.2)
    }

    public static func ratio(_ l1: Double, _ l2: Double) -> Double {
        let (a, b) = l1 > l2 ? (l1, l2) : (l2, l1)
        return (a + 0.05) / (b + 0.05)
    }

    /// 数字の色と背景の色の比
    public static func ratio(fg: String, bg: String) -> Double {
        ratio(luminance(rgb(fg)), luminance(rgb(bg)))
    }

    /// エフェクトがいちばん明るく光った所の色
    public static func effectPeak(bg: (Double, Double, Double), fx: (Double, Double, Double), strength: Double) -> (Double, Double, Double) {
        let k = effectPeak * strength
        return (bg.0 + (fx.0 - bg.0) * k, bg.1 + (fx.1 - bg.1) * k, bg.2 + (fx.2 - bg.2) * k)
    }
}
