import OnSecCore
import SwiftUI
import UIKit

/// スタジオ（デジタルのスタジオ時計）。見た目は 3 種類（docs/design/v6/studio.png）。
/// - ring：60 点の輪。1 秒ごとに点が 1 つずつ増え、0 秒で 1 つに戻る。中に 時:分、その下に 秒と秒の下の桁
/// - bar：時:分:秒を大きく、秒の下の桁は右に小さく。下に 60 目盛りのバー（15 秒ごとに少し高い）
/// - timecode：時・分・秒・秒の下の桁を同じ大きさで並べ、上に小さな見出し。縦長では時・分・秒を縦に積む
/// 色・書体・太さは見た目の設定のまま。時刻を合わせられていないときは、秒と秒の下の桁を「-」、輪とバーを消す。
struct StudioClock: View {
    let nowMs: Double
    let parts: TimeParts
    let look: Appearance
    /// 秒を信用できるか（一度も合わせられていなければ false）
    let trustSeconds: Bool
    /// 数字 1 文字と「:」の幅。数字は 1 桁ずつ同じ幅の枠に置く（幅がそろっていない書体でも、数字が左右に動かない）
    let metrics: DigitMetrics

    var body: some View {
        GeometryReader { geo in
            let palette = Palette(look)
            let d = TimeFormat.digits(parts, look.hourFormat)
            let hour = String(d.digits[0..<2]).trimmingCharacters(in: .whitespaces)
            let minute = String(d.digits[2..<4])
            let second = trustSeconds ? String(d.digits[4..<6]) : "--"
            let ms = nowMs - (nowMs / 1000).rounded(.down) * 1000
            let frac = trustSeconds ? StudioMath.fraction(ms: ms, digits: look.msDigits)
                : StudioMath.unknownFraction(digits: look.msDigits)
            let lit = trustSeconds ? StudioMath.litCount(second: parts.s) : 0
            let t = Texts(period: d.period, hour: hour, minute: minute, second: second, fraction: frac)
            switch look.studioFace {
            case .ring: ring(geo.size, t, lit: lit, palette: palette)
            case .bar: bar(geo.size, t, lit: lit, palette: palette)
            case .timecode:
                if geo.size.height > geo.size.width * DigitalLayout.portraitRatio {
                    stackedTimecode(geo.size, t, palette: palette)
                } else {
                    timecode(geo.size, t, palette: palette)
                }
            }
        }
    }

    private struct Texts {
        var period: String, hour: String, minute: String, second: String, fraction: String
    }

    private func font(_ size: CGFloat, weight: Int? = nil) -> Font {
        Font(FontRegistry.shared.font(look.font, weight: weight ?? look.weight, size: size))
    }

    /// 数字の並び。1 桁ずつ、いちばん広い数字の幅の枠に置く。空白の桁は幅だけ取る
    private func digits(_ s: String, _ size: CGFloat, _ p: Palette) -> some View {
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
    private func sep(_ size: CGFloat, _ p: Palette) -> some View {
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

    @ViewBuilder
    private func period(_ s: String, size: CGFloat, _ p: Palette) -> some View {
        if !s.isEmpty {
            Text(s).font(.system(size: size * 0.3, weight: .semibold)).foregroundStyle(p.sub)
                .lineLimit(1).fixedSize()
                .frame(height: size, alignment: .top).padding(.top, size * 0.12).padding(.trailing, size * 0.08)
        }
    }

    /// AM/PM・午前/午後の幅（数字の大きさに対する割合）
    private var periodEm: Double { DigitalLayout.periodEm(look.hourFormat) }
    /// 秒の下の桁の幅（「.」を含む。数字の大きさに対する割合）
    private func fractionEm(_ count: Int) -> Double {
        count == 0 ? 0 : metrics.sepEm + Double(count) * metrics.digitEm
    }

    // MARK: 60 点の輪

    private func ring(_ size: CGSize, _ t: Texts, lit: Int, palette p: Palette) -> some View {
        let side = min(size.width, size.height)
        // 時:分は輪の内側（幅の 7 割）に収める。時はいつも 2 桁ぶんで計算する（1 時と 10 時で大きさが変わらないように）
        let hm = min(side * 0.2, side * 0.7 / (4 * metrics.digitEm + metrics.sepEm + periodEm))
        let sec = hm * 0.55
        return ZStack {
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let r = side * 0.46
                let off = p.digit.opacity(0.13)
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
        let rowEm = 6 * metrics.digitEm + 2 * metrics.sepEm + periodEm + fractionEm(t.fraction.count)
        let s = min(size.height * 0.42, size.width * 0.94 / rowEm)
        let label = max(11, s * 0.13)
        let fracLabel = look.msDigits == 2 ? L("1/100", "1/100 s") : L("1/1000", "ms")
        return HStack(alignment: .bottom, spacing: 0) {
            period(t.period, size: s, p)
            group(L("時", "H"), t.hour.count == 1 ? " " + t.hour : t.hour, s, label, p)
            sep(s, p)
            group(L("分", "M"), t.minute, s, label, p)
            sep(s, p)
            group(L("秒", "S"), t.second, s, label, p)
            if !t.fraction.isEmpty {
                point(s, p, lift: true)
                group(fracLabel, t.fraction, s, label, p)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
    }

    /// 縦長：時・分・秒を縦に積み、右をそろえる。秒の下の桁は小さくしていちばん下に置く
    private func stackedTimecode(_ size: CGSize, _ t: Texts, palette p: Palette) -> some View {
        let small = 0.55
        let widest = max(2 * metrics.digitEm + periodEm, fractionEm(t.fraction.count) * small)
        let rows = 3.0 + (t.fraction.isEmpty ? 0 : small), gaps = t.fraction.isEmpty ? 2.0 : 3.0
        let gap = 0.16
        let s = min(size.width * 0.9 / widest, size.height * 0.96 / (rows + gaps * gap))
        return VStack(alignment: .trailing, spacing: s * gap) {
            HStack(spacing: 0) {
                period(t.period, size: s, p)
                digits(t.hour.count == 1 ? " " + t.hour : t.hour, s, p)
            }
            .frame(height: s)
            digits(t.minute, s, p).frame(height: s)
            digits(t.second, s, p).frame(height: s)
            if !t.fraction.isEmpty {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    point(s * small, p)
                    digits(t.fraction, s * small, p)
                }
                .frame(height: s * small)
            }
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
