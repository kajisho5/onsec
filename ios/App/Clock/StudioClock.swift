import OnSecCore
import SwiftUI
import UIKit

/// スタジオ（デジタルのスタジオ時計）。見た目は 3 種類（docs/design/v6/studio.png）。
/// - ring：60 点の輪。1 秒ごとに点が 1 つずつ増え、0 秒で 1 つに戻る。中に 時:分、その下に 秒と秒の下の桁
/// - bar：時:分:秒を大きく、秒の下の桁は右に小さく。下に 60 目盛りのバー（15 秒ごとに少し高い）
/// - timecode：時・分・秒・秒の下の桁を同じ大きさで並べ、上に小さな見出し
/// 色・書体・太さは見た目の設定のまま。時刻を合わせられていないときは、秒と秒の下の桁を「-」、輪とバーを消す。
struct StudioClock: View {
    let nowMs: Double
    let parts: TimeParts
    let look: Appearance
    /// 秒を信用できるか（一度も合わせられていなければ false）
    let trustSeconds: Bool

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
            case .timecode: timecode(geo.size, t, palette: palette)
            }
        }
    }

    private struct Texts {
        var period: String, hour: String, minute: String, second: String, fraction: String
    }

    private func font(_ size: CGFloat) -> Font {
        Font(FontRegistry.shared.font(look.font, weight: look.weight, size: size)).monospacedDigit()
    }

    private func sep(_ size: CGFloat, _ p: Palette, _ s: String = ":") -> some View {
        Text(s).font(font(size)).foregroundStyle(p.separator)
    }

    @ViewBuilder
    private func period(_ s: String, size: CGFloat, _ p: Palette) -> some View {
        if !s.isEmpty {
            Text(s).font(.system(size: size * 0.3, weight: .semibold)).foregroundStyle(p.sub)
                .frame(height: size, alignment: .top).padding(.top, size * 0.12).padding(.trailing, size * 0.08)
        }
    }

    // MARK: 60 点の輪

    private func ring(_ size: CGSize, _ t: Texts, lit: Int, palette p: Palette) -> some View {
        let side = min(size.width, size.height)
        let hm = side * 0.2
        let sec = side * 0.11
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
                    Text(t.hour).font(font(hm)).foregroundStyle(p.digit)
                    sep(hm, p)
                    Text(t.minute).font(font(hm)).foregroundStyle(p.digit)
                }
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(t.second).font(font(sec)).foregroundStyle(p.digit)
                    if !t.fraction.isEmpty {
                        sep(sec * 0.62, p, ".")
                        Text(t.fraction).font(font(sec * 0.62)).foregroundStyle(p.digit)
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .frame(maxWidth: side * 0.7)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: 大きな数字と 60 目盛りのバー

    private func bar(_ size: CGSize, _ t: Texts, lit: Int, palette p: Palette) -> some View {
        let big = min(size.height * 0.45, size.width * 0.17)
        let small = big * 0.45
        let barH = max(6, size.height * 0.035)
        return VStack(spacing: size.height * 0.08) {
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                period(t.period, size: big, p)
                Text(t.hour).font(font(big)).foregroundStyle(p.digit)
                sep(big, p)
                Text(t.minute).font(font(big)).foregroundStyle(p.digit)
                sep(big, p)
                Text(t.second).font(font(big)).foregroundStyle(p.digit)
                if !t.fraction.isEmpty {
                    sep(small, p, ".")
                    Text(t.fraction).font(font(small)).foregroundStyle(p.digit)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.2)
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
        let cols = 6 + 1 + Double(t.fraction.count) * 1.0 + (t.fraction.isEmpty ? 0 : 0.4)
        let s = min(size.height * 0.42, size.width / (cols * 0.66 + 1.4))
        let label = max(11, s * 0.13)
        let fracLabel = look.msDigits == 2 ? L("1/100秒", "1/100 s") : L("ミリ秒", "ms")
        return HStack(alignment: .bottom, spacing: 0) {
            period(t.period, size: s, p)
            group(L("時", "H"), t.hour.count == 1 ? " " + t.hour : t.hour, s, label, p)
            sep(s, p)
            group(L("分", "M"), t.minute, s, label, p)
            sep(s, p)
            group(L("秒", "S"), t.second, s, label, p)
            if !t.fraction.isEmpty {
                sep(s, p, ".")
                group(fracLabel, t.fraction, s, label, p)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.2)
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
    }

    private func group(_ name: String, _ value: String, _ s: CGFloat, _ label: CGFloat, _ p: Palette) -> some View {
        VStack(spacing: s * 0.06) {
            Text(name).font(.system(size: label, weight: .semibold)).tracking(label * 0.15).foregroundStyle(p.sub)
            Text(value).font(font(s)).foregroundStyle(p.digit)
        }
    }
}
