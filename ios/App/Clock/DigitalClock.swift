import OnSecCore
import SwiftUI
import UIKit

/// デジタルの時計（Web の web/src/clock/clockView.ts と同じ並べ方）。
/// 横長は 時:分:秒 の1行、縦長は 時:分 を上に小さく、秒を下に大きく。
/// 絵は「今の正しい時刻」だけから決める。秒が変わった桁だけ、秒の頭から 120 ミリ秒動かす（DigitAnim）。
struct DigitalClock: View {
    let nowMs: Double
    let zone: TimeZone
    let look: Appearance
    let metrics: DigitMetrics
    let layout: DigitalLayout
    /// 「視差効果を減らす」が入っているときは動かさない
    let reduceMotion: Bool

    var body: some View {
        let sec = (nowMs / 1000).rounded(.down)
        let cur = TimeFormat.digits(TimeFormat.zoned(sec * 1000, zone), look.hourFormat)
        let prev = TimeFormat.digits(TimeFormat.zoned((sec - 1) * 1000, zone), look.hourFormat)
        let elapsed = nowMs - sec * 1000
        let tr: OnSecCore.Transition = reduceMotion ? .instant : look.transition
        let palette = Palette(look)

        let cells = (0..<6).map { i in
            DigitCell(
                cur: cur.digits[i], prev: prev.digits[i], elapsedMs: elapsed, transition: tr,
                look: look, metrics: metrics, color: palette.digit
            )
        }
        let hourShown = cur.hourDigits == 1 ? 1 : 0

        if layout.portrait {
            VStack(spacing: layout.gap) {
                HStack(spacing: 0) {
                    period(cur.period, size: layout.hmSize, palette: palette)
                    ForEach(hourShown..<4, id: \.self) { i in
                        if i == 2 { separator(size: layout.hmSize, palette: palette) }
                        cells[i].font(size: layout.hmSize)
                    }
                }
                HStack(spacing: 0) {
                    cells[4].font(size: layout.size)
                    cells[5].font(size: layout.size)
                }
            }
            .accessibilityElement(children: .ignore)
        } else {
            HStack(spacing: 0) {
                period(cur.period, size: layout.size, palette: palette)
                ForEach(hourShown..<6, id: \.self) { i in
                    if i == 2 || i == 4 { separator(size: layout.size, palette: palette) }
                    cells[i].font(size: layout.size)
                }
            }
            .accessibilityElement(children: .ignore)
        }
    }

    /// 「:」。数字より細く、区切りの色
    private func separator(size: Double, palette: Palette) -> some View {
        Text(":")
            .font(Font(FontRegistry.shared.font(look.font, weight: 400, size: size)))
            .foregroundStyle(palette.separator)
            .frame(width: metrics.sepEm * size, height: size)
            .offset(y: baselineShift(size))
    }

    /// AM/PM・午前/午後。数字の 0.3 倍、時の左上に補足の色
    @ViewBuilder
    private func period(_ p: String, size: Double, palette: Palette) -> some View {
        if !p.isEmpty {
            Text(p)
                .font(.system(size: size * 0.3, weight: .semibold))
                .foregroundStyle(palette.sub)
                .lineLimit(1)
                .fixedSize()
                .padding(.trailing, size * 0.3 * 0.25)
                .frame(height: size, alignment: .top)
                .padding(.top, size * 0.3 * 0.42)
        }
    }

    /// 文字の中心を枠の中心にそろえる（Web の line-height 1 と同じ置き方）
    private func baselineShift(_ size: Double) -> Double {
        DigitCell.baselineShift(metrics, size)
    }
}

/// 1桁。古い数字と新しい数字を重ね、切り替わりの動きを付ける
@MainActor
struct DigitCell {
    let cur: Character
    let prev: Character
    let elapsedMs: Double
    let transition: OnSecCore.Transition
    let look: Appearance
    let metrics: DigitMetrics
    let color: Color

    func font(size: Double) -> some View {
        let f = Font(FontRegistry.shared.font(look.font, weight: look.weight, size: size))
        let frame = cur != prev ? DigitAnim.frame(transition, elapsedMs: elapsedMs) : (old: nil, new: DigitLayer())
        let shift = Self.baselineShift(metrics, size)
        return ZStack {
            if let o = frame.old { glyph(prev, f, o, size, shift) }
            glyph(cur, f, frame.new, size, shift)
        }
        .frame(width: metrics.digitEm * size, height: size)
        // スライドとロールは、桁の上下で切る（左右ははみ出してよい）
        .mask(Rectangle().padding(.horizontal, -size * 0.5).padding(.vertical, transition == .slide || transition == .roll ? 0 : -size))
    }

    private func glyph(_ c: Character, _ f: Font, _ l: DigitLayer, _ size: Double, _ shift: Double) -> some View {
        Text(c == " " ? "" : String(c))
            .font(f)
            .foregroundStyle(color)
            .fixedSize()
            .offset(y: shift)
            .scaleEffect(x: 1, y: l.scaleY, anchor: .center)
            .offset(y: l.dy * size)
            .opacity(l.opacity)
            .blur(radius: l.blur * size)
    }

    /// SwiftUI は文字の行の高さ（上端〜下端）の真ん中に置く。Web（line-height 1）は、
    /// 文字の大きさ 1em の枠の中で、上端と下端の余りを上下に等分して置く。その差だけずらす
    static func baselineShift(_ m: DigitMetrics, _ size: Double) -> Double {
        // SwiftUI：枠の中心 = 行の中心 → ベースラインは中心から (asc - desc)/2 下
        let swiftBaseline = 0.5 + (m.ascender - m.descender) / 2
        return (m.baselineEm - swiftBaseline) * size
    }
}
