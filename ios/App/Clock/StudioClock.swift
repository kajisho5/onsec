import OnSecCore
import SwiftUI
import UIKit

/// スタジオ（デジタルのスタジオ時計）。見た目は 3 種類（docs/design/v6/studio.png）。
/// - ring：60 点の輪。1 秒ごとに点が 1 つずつ増えて 0 秒で 1 つに戻る（積算）か、明るい点が 1 秒で 1 周する（スイープ）。中に 時:分、その下に 秒と秒の下の桁
/// - bar：時:分:秒を大きく、秒の下の桁は右に小さく。下に 60 目盛りのバー（15 秒ごとに少し高い）
/// - timecode：SMPTE のタイムコード（時:分:秒:フレーム）を同じ大きさで並べ、上に小さな見出し。縦長では時・分・秒を縦に積む
/// 色・書体・太さは見た目の設定のまま。時刻を合わせられていないときは、秒と秒の下の桁を「-」、輪とバーを消す。
struct StudioClock: View {
    let nowMs: Double
    let parts: TimeParts
    let look: Appearance
    /// 秒を信用できるか（一度も合わせられていなければ false）
    let trustSeconds: Bool
    /// 数字 1 文字と「:」の幅。数字は 1 桁ずつ同じ幅の枠に置く（幅がそろっていない書体でも、数字が左右に動かない）
    let metrics: DigitMetrics
    /// 出している地域と、デュアルゾーンの 2 つめの地域
    let primary: TimeZone
    let second: TimeZone

    var body: some View {
        GeometryReader { geo in
            let palette = Palette(look)
            let ms = nowMs - (nowMs / 1000).rounded(.down) * 1000
            let tc = look.studioFace.showsTimecode ? Timecode(msOfDay: Timecode.msOfDay(parts, ms: ms), rate: look.timecodeRate) : nil
            let frac = trustSeconds ? StudioMath.fraction(ms: ms, digits: look.msDigits)
                : StudioMath.unknownFraction(digits: look.msDigits)
            let lit = trustSeconds ? StudioMath.litCount(second: parts.s) : 0
            let t = texts(parts, fraction: frac)
            // タイムコードはいつも 24 時間表示。番号は SMPTE の数え方のまま出す
            let code = tc.map { c in
                Texts(period: "", hour: TimeFormat.pad2(trustSeconds ? c.h : parts.h), minute: TimeFormat.pad2(trustSeconds ? c.m : parts.mi),
                      second: trustSeconds ? TimeFormat.pad2(c.s) : "--", fraction: trustSeconds ? TimeFormat.pad2(c.f) : "--")
            } ?? t
            switch look.studioFace {
            case .ring: ring(geo.size, t, lit: lit, ms: ms, palette: palette)
            case .bar: bar(geo.size, t, lit: lit, palette: palette)
            case .timecode:
                if geo.size.height > geo.size.width * DigitalLayout.portraitRatio {
                    stackedTimecode(geo.size, code, palette: palette)
                } else {
                    timecode(geo.size, code, palette: palette)
                }
            case .led: ledRing(geo.size, t, lit: lit, palette: palette)
            case .dual: dual(geo.size, t, code: code, palette: palette)
            case .backtime: backtime(geo.size, t, palette: palette)
            case .zones: zones(geo.size, t, palette: palette)
            }
        }
    }

    /// 時・分・秒の文字
    func texts(_ parts: TimeParts, fraction: String = "") -> Texts {
        let d = TimeFormat.digits(parts, look.hourFormat)
        return Texts(
            period: d.period, hour: String(d.digits[0..<2]).trimmingCharacters(in: .whitespaces), minute: String(d.digits[2..<4]),
            second: trustSeconds ? String(d.digits[4..<6]) : "--", fraction: fraction
        )
    }

    struct Texts {
        var period: String, hour: String, minute: String, second: String, fraction: String
    }

    private func font(_ size: CGFloat, weight: Int? = nil) -> Font {
        Font(FontRegistry.shared.font(look.font, weight: weight ?? look.weight, size: size))
    }

    /// 数字の並び。1 桁ずつ、いちばん広い数字の幅の枠に置く。空白の桁は幅だけ取る
    func digits(_ s: String, _ size: CGFloat, _ p: Palette) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            ForEach(Array(s.enumerated()), id: \.offset) { _, c in
                Text(c == " " ? "0" : String(c))
                    .font(font(size)).foregroundStyle(p.digit)
                    .fixedSize()
                    .frame(width: metrics.digitEm * size)
                    .opacity(c == " " ? 0 : 1)
            }
        }
    }

    /// 「:」。デジタルと同じく太さ 400 で、「:」の幅の枠に置く
    func sep(_ size: CGFloat, _ p: Palette) -> some View {
        Text(":").font(font(size, weight: 400)).foregroundStyle(p.separator)
            .fixedSize()
            .frame(width: metrics.sepEm * size)
    }

    /// 秒と秒の下の桁の間の点。書体の「.」は幅がなかったり見えなかったりする（7 セグの書体など）ので、丸を描く。
    /// 基準線にそろえる並びではそのまま置き、下端にそろえる並び（lift が true）では基準線の高さまで上げる
    private func point(_ size: CGFloat, _ p: Palette, lift: Bool = false) -> some View {
        Circle().fill(p.separator)
            .frame(width: size * 0.13, height: size * 0.13)
            .frame(width: metrics.sepEm * size)
            .padding(.bottom, lift ? metrics.descender * size : 0)
    }

    /// 秒とフレームの間。ノンドロップは「:」、ドロップフレームは「;」。
    /// 「;」のない書体（7 セグなど）では、同じ意味で使われる「.」にする
    @ViewBuilder
    func frameSep(_ size: CGFloat, _ p: Palette, lift: Bool) -> some View {
        if !look.timecodeRate.dropFrame {
            sep(size, p)
        } else if FontRegistry.has(";", in: FontRegistry.shared.font(look.font, weight: 400, size: 20)) {
            Text(";").font(font(size, weight: 400)).foregroundStyle(p.separator)
                .fixedSize()
                .frame(width: metrics.sepEm * size)
        } else {
            point(size, p, lift: lift)
        }
    }

    @ViewBuilder
    func period(_ s: String, size: CGFloat, _ p: Palette) -> some View {
        if !s.isEmpty {
            Text(s).font(.system(size: size * 0.3, weight: .semibold)).foregroundStyle(p.sub)
                .lineLimit(1).fixedSize()
                .frame(height: size, alignment: .top).padding(.top, size * 0.12).padding(.trailing, size * 0.08)
        }
    }

    /// AM/PM・午前/午後の幅（数字の大きさに対する割合）
    var periodEm: Double { DigitalLayout.periodEm(look.hourFormat) }
    /// 秒の下の桁の幅（「.」を含む。数字の大きさに対する割合）
    private func fractionEm(_ count: Int) -> Double {
        count == 0 ? 0 : metrics.sepEm + Double(count) * metrics.digitEm
    }

    // MARK: 60 点の輪

    private func ring(_ size: CGSize, _ t: Texts, lit: Int, ms: Double, palette p: Palette) -> some View {
        let side = min(size.width, size.height)
        // 時:分は輪の内側（幅の 7 割）に収める。時はいつも 2 桁ぶんで計算する（1 時と 10 時で大きさが変わらないように）
        let hm = min(side * 0.2, side * 0.7 / (4 * metrics.digitEm + metrics.sepEm + periodEm))
        let sec = hm * 0.55
        return ZStack {
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let r = side * 0.46
                let off = p.digit.opacity(0.13)
                if look.ringMotion == .sweep {
                    sweepRing(ctx, center: c, radius: r, side: side, lit: lit, ms: ms, p)
                    return
                }
                for i in 0..<60 {
                    let a = Double(i) / 60 * 2 * .pi - .pi / 2
                    let big = i % 5 == 0
                    let dot = side * (big ? 0.017 : 0.012)
                    let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - dot, y: pt.y - dot, width: dot * 2, height: dot * 2)),
                             with: .color(i < lit ? p.digit : off))
                    if big {
                        // 5 秒ごとの目印（内側の点）は、いつも光らせておく
                        let r2 = r * 0.88, m = side * 0.009
                        let q = CGPoint(x: c.x + r2 * cos(a), y: c.y + r2 * sin(a))
                        ctx.fill(Path(ellipseIn: CGRect(x: q.x - m, y: q.y - m, width: m * 2, height: m * 2)),
                                 with: .color(trustSeconds ? p.digit : off))
                    }
                }
            }
            VStack(spacing: side * 0.03) {
                HStack(spacing: 0) {
                    period(t.period, size: hm, p)
                    digits(t.hour, hm, p)
                    sep(hm, p)
                    digits(t.minute, hm, p)
                }
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    digits(t.second, sec, p)
                    if !t.fraction.isEmpty {
                        point(sec * 0.62, p)
                        digits(t.fraction, sec * 0.62, p)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// リングスイープ：外側の明るい点が尾を引いて 1 秒で 1 周し、真上を通る瞬間が秒の頭。内側の小さい点は秒の積算
    private func sweepRing(_ ctx: GraphicsContext, center c: CGPoint, radius r: CGFloat, side: CGFloat, lit: Int, ms: Double, _ p: Palette) {
        func dot(_ i: Int, _ r: CGFloat, _ size: CGFloat, _ opacity: Double) {
            let a = Double(i) / 60 * 2 * .pi - .pi / 2
            let rect = CGRect(x: c.x + r * cos(a) - size, y: c.y + r * sin(a) - size, width: size * 2, height: size * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(p.digit.opacity(opacity)))
        }
        for i in 0..<60 {
            let k = trustSeconds ? StudioMath.sweepLevel(index: i, ms: ms) : 0
            dot(i, r, side * (0.011 + 0.01 * k), 0.13 + 0.87 * k)
            dot(i, r * 0.885, side * 0.0055, i < lit ? 0.85 : 0.15)
        }
    }

    /// LED スタジオ：同じ大きさの 60 点の輪と、その外側でいつも光る 12 点。中に 7 セグの 時:分 と 秒
    private func ledRing(_ size: CGSize, _ t: Texts, lit: Int, palette p: Palette) -> some View {
        let side = min(size.width, size.height)
        let hm = min(side * 0.21, side * 0.7 / (4 * metrics.digitEm + metrics.sepEm + periodEm))
        return ZStack {
            Canvas { ctx, sz in
                let dot = side * 0.0135
                func fill(_ i: Int, _ r: CGFloat, _ opacity: Double) {
                    let a = Double(i) / 60 * 2 * .pi - .pi / 2
                    let rect = CGRect(x: sz.width / 2 + r * cos(a) - dot, y: sz.height / 2 + r * sin(a) - dot, width: dot * 2, height: dot * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(p.digit.opacity(opacity)))
                }
                for i in 0..<60 {
                    fill(i, side * 0.435, i < lit ? 1 : 0.14)
                    if i % 5 == 0 { fill(i, side * 0.48, trustSeconds ? 1 : 0.14) }
                }
            }
            VStack(spacing: side * 0.045) {
                HStack(spacing: 0) {
                    period(t.period, size: hm, p)
                    digits(t.hour, hm, p)
                    sep(hm, p)
                    digits(t.minute, hm, p)
                }
                digits(t.second, hm * 0.66, p)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: 大きな数字と 60 目盛りのバー

    private func bar(_ size: CGSize, _ t: Texts, lit: Int, palette p: Palette) -> some View {
        let d = metrics.digitEm, s = metrics.sepEm
        let rowEm = 6 * d + 2 * s + periodEm + 0.45 * fractionEm(t.fraction.count)
        let big = min(size.height * 0.45, size.width * 0.94 / rowEm)
        let small = big * 0.45
        let barH = max(6, size.height * 0.035)
        return VStack(spacing: size.height * 0.08) {
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                period(t.period, size: big, p)
                digits(t.hour, big, p)
                sep(big, p)
                digits(t.minute, big, p)
                sep(big, p)
                digits(t.second, big, p)
                if !t.fraction.isEmpty {
                    point(small, p)
                    digits(t.fraction, small, p)
                }
            }
            VStack(spacing: barH * 0.6) {
                HStack(alignment: .bottom, spacing: max(1.5, size.width * 0.003)) {
                    ForEach(0..<60, id: \.self) { i in
                        Rectangle()
                            .fill(i < lit ? p.digit : p.digit.opacity(0.13))
                            .frame(height: i % 15 == 0 ? barH * 1.6 : barH)
                    }
                }
                .frame(height: barH * 1.6, alignment: .bottom)
                HStack {
                    ForEach(["0", "15", "30", "45"], id: \.self) { s in
                        Text(s).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text("60")
                }
                .font(.system(size: max(10, barH * 1.4)).monospacedDigit())
                .foregroundStyle(p.sub)
            }
            .padding(.horizontal, size.width * 0.04)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
    }

    // MARK: タイムコード風

    private func timecode(_ size: CGSize, _ t: Texts, palette p: Palette) -> some View {
        let rowEm = 8 * metrics.digitEm + 3 * metrics.sepEm
        let s = min(size.height * 0.42, size.width * 0.94 / rowEm)
        let label = max(11, s * 0.13)
        return HStack(alignment: .bottom, spacing: 0) {
            group("H", t.hour, s, label, p)
            sep(s, p)
            group("M", t.minute, s, label, p)
            sep(s, p)
            group("S", t.second, s, label, p)
            frameSep(s, p, lift: true)
            group("F", t.fraction, s, label, p)
        }
        .overlay(alignment: .topTrailing) {
            // フレームレートは数字の下に小さく出す
            Text(look.timecodeRate.label).font(.system(size: label, weight: .semibold)).foregroundStyle(p.sub)
                .fixedSize()
                .frame(maxHeight: .infinity, alignment: .bottom).offset(y: label * 1.5)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
    }

    /// 縦長：時・分・秒を縦に積み、右をそろえる。秒の下の桁は小さくしていちばん下に置く
    private func stackedTimecode(_ size: CGSize, _ t: Texts, palette p: Palette) -> some View {
        let small = 0.55
        let widest = 2 * metrics.digitEm
        let rows = 3.0 + small, gaps = 3.0
        let gap = 0.16
        let s = min(size.width * 0.9 / widest, size.height * 0.96 / (rows + gaps * gap))
        return VStack(alignment: .trailing, spacing: s * gap) {
            digits(t.hour, s, p).frame(height: s)
            digits(t.minute, s, p).frame(height: s)
            digits(t.second, s, p).frame(height: s)
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                Text(look.timecodeRate.label).font(.system(size: max(11, s * 0.1), weight: .semibold)).foregroundStyle(p.sub).fixedSize()
                Spacer(minLength: 0)
                frameSep(s * small, p, lift: false)
                digits(t.fraction, s * small, p)
            }
            .frame(width: s * widest, height: s * small)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
    }

    private func group(_ name: String, _ value: String, _ s: CGFloat, _ label: CGFloat, _ p: Palette) -> some View {
        VStack(spacing: s * 0.06) {
            Text(name).font(.system(size: label, weight: .semibold)).tracking(label * 0.15).foregroundStyle(p.sub)
                .lineLimit(1).fixedSize()
            digits(value, s, p)
        }
    }
}
