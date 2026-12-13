import Foundation

// アナログ時計の文字盤15種（Web の web/src/clock/analogFaces.ts を写したもの）。
// 座標は中心が (0,0)、1辺 300 の正方形。針は真上（12時）を向いた形で持ち、角度は描く側が回す。
// 色は役割で持つ：digit（針・主な数字）、sep（目盛り）、sub（細かい目盛り・小さな文字）、bg（地）。

public enum FaceColor: Sendable, Equatable { case digit, sep, sub, bg }

public struct FacePoint: Sendable, Equatable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// 文字盤や針を作る部品。rotate は中心のまわりに回す角度（度。時計回り）
public enum FaceMark: Sendable, Equatable {
    case line(from: FacePoint, to: FacePoint, width: Double, color: FaceColor, round: Bool, rotate: Double)
    case rect(x: Double, y: Double, w: Double, h: Double, color: FaceColor, rotate: Double)
    case circle(center: FacePoint, r: Double, fill: FaceColor?, stroke: FaceColor?, lineWidth: Double)
    /// 文字。at は文字の真ん中（上下も真ん中）
    case text(String, at: FacePoint, size: Double, weight: Int, color: FaceColor)
    case polygon([FacePoint], fill: FaceColor?, stroke: FaceColor?, lineWidth: Double)
}

/// 秒の見せ方
public enum SecondStyle: String, Sendable {
    case hand // 秒針
    case dots // 外周の60個の点が満ちていく
    case dot // 外周を1つの点が回る
    case sector // 12時から今の秒まで扇形が広がる
    case lit // 文字盤の点・目盛りが、12時から今の秒まで光る（実物風。光った文字盤の画像を重ねる）
}

public struct AnalogFaceDef: Sendable {
    public var id: String
    public var ja: String
    public var en: String
    public var dial: [FaceMark]
    public var hour: [FaceMark]
    public var minute: [FaceMark]
    public var second: [FaceMark]
    public var secondStyle: SecondStyle
    /// 24時間で1周する時針
    public var h24: Bool
    /// 文字盤の下にデジタルの時刻を出す（文字の下の線の y と、文字の大きさ）
    public var digital: (y: Double, size: Double)?
    public var cap: [FaceMark]
    /// 実物風（画像の文字盤）。画像は ios/Faces/<dir>/ に置く。色の設定は効かない
    public var photo: String?

    public func label(japanese: Bool = Lang.ja) -> String { japanese ? ja : en }
    /// 光った文字盤の画像を重ねる
    public var hasDialOn: Bool { photo != nil && secondStyle == .lit }
}

/// 外周を1つの点が回る秒（Web の analogLayers.ts の SECOND_DOT）
public let secondDot: [FaceMark] = [.circle(center: FacePoint(0, -140), r: 6, fill: .digit, stroke: nil, lineWidth: 0)]

private func at(_ deg: Double, _ r: Double) -> FacePoint {
    let a = deg * .pi / 180
    return FacePoint((r * sin(a) * 100).rounded() / 100, (-r * cos(a) * 100).rounded() / 100)
}

/// 60本の目盛り。5本ごとに太く長い
private func ticks(r: Double, major: Double, minor: Double, mw: Double, nw: Double, skipMinor: Bool = false) -> [FaceMark] {
    (0..<60).compactMap { i in
        let big = i % 5 == 0
        if !big && skipMinor { return nil }
        let len = big ? major : minor
        return .line(from: FacePoint(0, -r), to: FacePoint(0, -r + len), width: big ? mw : nw, color: big ? .sep : .sub, round: false, rotate: Double(i) * 6)
    }
}

private func labels(_ texts: [String], r: Double, size: Double, weight: Int = 500, color: FaceColor = .digit, first: FaceColor? = nil) -> [FaceMark] {
    let step = 360 / Double(texts.count)
    return texts.enumerated().compactMap { i, t in
        if t.isEmpty { return nil }
        let c = i == 0 ? (first ?? color) : color
        return .text(t, at: at(Double(i) * step, r), size: size, weight: weight, color: c)
    }
}

/// 棒の針（中心から len、反対側に tail）
private func bar(_ len: Double, _ w: Double, _ color: FaceColor = .digit, tail: Double = 0, round: Bool = false) -> [FaceMark] {
    [.line(from: FacePoint(0, tail), to: FacePoint(0, -len), width: w, color: color, round: round, rotate: 0)]
}

/// 先が細くなる針
private func sword(_ len: Double, _ w: Double, _ color: FaceColor = .digit, fill: Bool = true) -> [FaceMark] {
    let pts = [FacePoint(-w / 2, 8), FacePoint(-w / 2, -len * 0.82), FacePoint(0, -len), FacePoint(w / 2, -len * 0.82), FacePoint(w / 2, 8)]
    return [fill ? .polygon(pts, fill: color, stroke: nil, lineWidth: 0) : .polygon(pts, fill: nil, stroke: color, lineWidth: 2)]
}

private func dotCap(_ r: Double, _ color: FaceColor = .digit) -> [FaceMark] {
    [.circle(center: FacePoint(0, 0), r: r, fill: color, stroke: nil, lineWidth: 0)]
}

private func photoFace(_ id: String, _ ja: String, _ en: String, dir: String, second: SecondStyle) -> AnalogFaceDef {
    AnalogFaceDef(id: id, ja: ja, en: en, dial: [], hour: [], minute: [], second: [], secondStyle: second, h24: false, digital: nil, cap: [], photo: dir)
}

private let roman = ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
private let arabic = ["12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"]
private let seconds = (0..<12).map { String(format: "%02d", $0 * 5) }

extension AnalogFaceDef {
    public static let all: [AnalogFaceDef] = [
        AnalogFaceDef(
            id: "station", ja: "駅・スタジオ", en: "Station",
            dial: (0..<12).map { .rect(x: -3.5, y: -118, w: 7, h: 20, color: .sep, rotate: Double($0) * 30) },
            hour: bar(70, 11, tail: 12), minute: bar(104, 7, tail: 14), second: [],
            secondStyle: .dots, h24: false, digital: nil, cap: dotCap(8), photo: nil
        ),
        AnalogFaceDef(
            id: "countdown", ja: "秒読み", en: "Countdown",
            dial: ticks(r: 140, major: 15, minor: 8, mw: 3, nw: 1.6) + labels(seconds, r: 108, size: 17, weight: 600, color: .sub, first: .digit),
            hour: bar(50, 7, .sep, round: true), minute: bar(74, 5, .sep, round: true), second: bar(136, 4.5, .digit, tail: 28, round: true),
            secondStyle: .hand, h24: false, digital: nil, cap: dotCap(8), photo: nil
        ),
        AnalogFaceDef(
            id: "minimal", ja: "ミニマル", en: "Minimal",
            dial: ticks(r: 142, major: 18, minor: 6, mw: 3.5, nw: 1.5),
            hour: bar(76, 6, round: true), minute: bar(116, 4, round: true), second: bar(128, 1.8, .sep, tail: 26),
            secondStyle: .hand, h24: false, digital: nil,
            cap: dotCap(5) + [.circle(center: FacePoint(0, 0), r: 2.2, fill: .bg, stroke: nil, lineWidth: 0)], photo: nil
        ),
        AnalogFaceDef(
            id: "roman", ja: "ローマ数字", en: "Roman",
            dial: ticks(r: 142, major: 8, minor: 4, mw: 2, nw: 1) + labels(roman, r: 112, size: 22, weight: 400),
            hour: sword(72, 9), minute: sword(110, 6), second: bar(126, 1.6, .sep, tail: 24),
            secondStyle: .hand, h24: false, digital: nil, cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "numerals", ja: "数字", en: "Numerals",
            dial: ticks(r: 142, major: 10, minor: 5, mw: 2.5, nw: 1.2) + labels(arabic, r: 110, size: 26, weight: 600),
            hour: bar(70, 8, tail: 10, round: true), minute: bar(106, 5, tail: 12, round: true), second: bar(128, 2, .sep, tail: 26, round: true),
            secondStyle: .hand, h24: false, digital: nil, cap: dotCap(7), photo: nil
        ),
        AnalogFaceDef(
            id: "bold", ja: "太い目盛り", en: "Bold Ticks",
            dial: (0..<60).map { i in
                i % 5 == 0
                    ? .rect(x: -5, y: -142, w: 10, h: 34, color: .sep, rotate: Double(i) * 6)
                    : .rect(x: -1.5, y: -142, w: 3, h: 12, color: .sub, rotate: Double(i) * 6)
            },
            hour: [.rect(x: -7, y: -80, w: 14, h: 96, color: .digit, rotate: 0)],
            minute: [.rect(x: -5, y: -124, w: 10, h: 142, color: .digit, rotate: 0)],
            second: bar(128, 2.5, .sep, tail: 30),
            secondStyle: .hand, h24: false, digital: nil, cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "dotsec", ja: "秒の点", en: "Second Dot",
            dial: ticks(r: 128, major: 12, minor: 0, mw: 3, nw: 0, skipMinor: true)
                + (0..<60).map { .circle(center: at(Double($0) * 6, 140), r: 1.6, fill: .sub, stroke: nil, lineWidth: 0) },
            hour: bar(64, 8, round: true), minute: bar(100, 5, round: true), second: secondDot,
            secondStyle: .dot, h24: false, digital: nil, cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "radar", ja: "秒の扇", en: "Second Sector",
            dial: ticks(r: 142, major: 12, minor: 5, mw: 2.5, nw: 1.2),
            hour: bar(64, 8, round: true), minute: bar(100, 5, round: true), second: [],
            secondStyle: .sector, h24: false, digital: nil, cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "quarter", ja: "12・3・6・9", en: "12·3·6·9",
            dial: ticks(r: 142, major: 10, minor: 4, mw: 2.5, nw: 1) + labels(["12", "", "", "3", "", "", "6", "", "", "9", "", ""], r: 112, size: 34, weight: 700),
            hour: bar(68, 9, round: true), minute: bar(104, 6, round: true), second: bar(126, 2, .sep, tail: 26, round: true),
            secondStyle: .hand, h24: false, digital: nil, cap: dotCap(7), photo: nil
        ),
        AnalogFaceDef(
            id: "h24", ja: "24時間", en: "24-Hour",
            dial: ticks(r: 142, major: 10, minor: 5, mw: 2.5, nw: 1.2) + labels((0..<24).map { $0 % 2 == 0 ? String($0) : "·" }, r: 114, size: 17, weight: 600),
            hour: sword(70, 10), minute: bar(108, 4, tail: 12, round: true), second: bar(130, 1.8, .sep, tail: 26),
            secondStyle: .hand, h24: true, digital: nil, cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "dual", ja: "デジタル併記", en: "With Digital",
            dial: ticks(r: 142, major: 14, minor: 6, mw: 3, nw: 1.4),
            hour: bar(66, 7, round: true), minute: bar(104, 4.5, round: true), second: bar(128, 2, .sep, tail: 24, round: true),
            secondStyle: .hand, h24: false, digital: (58, 24), cap: dotCap(6), photo: nil
        ),
        AnalogFaceDef(
            id: "outline", ja: "線だけ", en: "Lines Only",
            dial: [.circle(center: FacePoint(0, 0), r: 144, fill: nil, stroke: .sep, lineWidth: 2)]
                + ticks(r: 144, major: 14, minor: 0, mw: 2, nw: 0, skipMinor: true),
            hour: sword(72, 12, fill: false), minute: sword(112, 9, fill: false), second: bar(132, 1.4, .digit, tail: 24),
            secondStyle: .hand, h24: false, digital: nil,
            cap: [.circle(center: FacePoint(0, 0), r: 6, fill: .bg, stroke: .digit, lineWidth: 2)], photo: nil
        ),
        // 実物風（Blender で描いた画像）
        photoFace("photo-studio", "スタジオ", "Studio", dir: "studio", second: .lit),
        photoFace("photo-steel", "金属", "Steel", dir: "steel", second: .hand),
        photoFace("photo-glass", "ガラスと光", "Glass & Light", dir: "glass", second: .lit),
    ]

    public static func find(_ id: String) -> AnalogFaceDef { all.first { $0.id == id } ?? all[0] }
}

/// 針の角度と、秒の見せ方の計算（Web の analogFaces.ts の handAngles、analog.ts の litPath・sectorPath と同じ）
public enum AnalogMath {
    /// 12時が 0、時計回りの度。tick なら秒は整数の秒だけ進む
    public static func handAngles(h: Int, mi: Int, s: Int, ms: Double, motion: SecondMotion, h24: Bool) -> (hour: Double, minute: Double, second: Double) {
        let sec = motion == .sweep ? Double(s) + ms / 1000 : Double(s)
        let min = Double(mi) + sec / 60
        let hour = h24 ? (Double(h) + min / 60) * 15 : (Double(h % 12) + min / 60) * 30
        return (hour, min * 6, sec * 6)
    }

    /// 光った文字盤を見せる範囲（度）。12時の点から s 秒の点まで、点と点の間（前後 3 度）で切る。59 秒は全部（nil）
    public static func litRange(_ s: Int) -> (from: Double, to: Double)? {
        if s >= 59 { return nil }
        return (-3, Double(s) * 6 + 3)
    }

    /// 外周の点のうち、光らせる数（0 秒は1つ目だけ光る）
    public static func dotsOn(_ s: Int) -> Int { s + 1 }
}
