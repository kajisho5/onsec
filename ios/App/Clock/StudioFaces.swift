import OnSecCore
import SwiftUI

/// スタジオの追加の文字盤（docs/design/v11/faces.png）：実時刻とタイムコード、正時までの残り、2 つの地域。
/// 数字の部品（1 桁ずつ同じ幅の枠）は StudioClock のものを使う
extension StudioClock {
    /// 細い仕切り線
    private func rule(_ p: Palette) -> some View { Rectangle().fill(p.sub.opacity(0.35)).frame(height: 1.5) }

    /// 時:分:秒の 1 行
    private func hms(_ t: Texts, _ s: CGFloat, _ p: Palette) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            period(t.period, size: s, p)
            digits(t.hour.count == 1 ? " " + t.hour : t.hour, s, p)
            sep(s, p)
            digits(t.minute, s, p)
            sep(s, p)
            digits(t.second, s, p)
        }
    }

    private var hmsEm: Double { 6 * metrics.digitEm + 2 * metrics.sepEm + periodEm }

    /// デュアル：上に実時刻、下にタイムコード
    func dual(_ size: CGSize, _ t: Texts, code: Texts, palette p: Palette) -> some View {
        let tcEm = 8 * metrics.digitEm + 3 * metrics.sepEm
        let wide = size.width > size.height
        let label = max(12, min(size.width * 0.026, 26))
        let big = min(size.height * (wide ? 0.42 : 0.24), size.width * 0.96 / hmsEm)
        // 横長では、左に「TC」とフレームレートを置く幅（label の 5 倍）をあける
        let small = min(size.height * 0.24, (size.width * 0.96 - (wide ? label * 5 : 0)) / tcEm)
        let name = VStack(alignment: .leading, spacing: 2) {
            Text("TC")
            Text(look.timecodeRate.label)
        }
        .font(.system(size: label, weight: .semibold)).foregroundStyle(p.sub).fixedSize()
        let row = HStack(alignment: .lastTextBaseline, spacing: 0) {
            digits(code.hour, small, p)
            sep(small, p)
            digits(code.minute, small, p)
            sep(small, p)
            digits(code.second, small, p)
            frameSep(small, p, lift: false)
            digits(code.fraction, small, p)
        }
        return VStack(spacing: size.height * 0.03) {
            hms(t, big, p)
            rule(p)
            if wide {
                HStack(alignment: .lastTextBaseline) { name; Spacer(minLength: 8); row }
            } else {
                VStack(alignment: .leading, spacing: 6) { name; row }
            }
        }
        .frame(width: size.width * 0.96).frame(width: size.width, height: size.height)
    }

    /// 正時カウントダウン：次の正時までの残り。下のバーは、いまの 1 時間のうち過ぎた分
    func backtime(_ size: CGSize, _ t: Texts, palette p: Palette) -> some View {
        let b = Backtime(parts)
        let end = TimeFormat.hourParts(b.targetHour, look.hourFormat)
        let em = 4 * metrics.digitEm + metrics.sepEm
        let big = min(size.height * 0.58, size.width * 0.94 / em)
        let top = max(16, min(size.height * 0.09, size.width * 0.045))
        let barH = max(8, min(size.height * 0.08, 40))
        let target = "\(end.period.isEmpty ? "" : end.period + " ")\(end.hour):00"
        return VStack(spacing: size.height * 0.03) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("\(target) まで", "To \(target)")).font(.system(size: top, weight: .medium).monospacedDigit()).foregroundStyle(p.sub)
                Spacer(minLength: 8)
                hms(t, top * 1.25, p)
            }
            .lineLimit(1)
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                digits(trustSeconds ? TimeFormat.pad2(b.minutes) : "--", big, p)
                sep(big, p)
                digits(trustSeconds ? TimeFormat.pad2(b.seconds) : "--", big, p)
            }
            HStack(alignment: .bottom, spacing: max(1.5, size.width * 0.005)) {
                ForEach(0..<60, id: \.self) { i in
                    Rectangle().fill(p.digit.opacity(i < parts.mi ? 0.95 : 0.15)).frame(height: i % 15 == 0 ? barH : barH * 0.78)
                }
            }
            .frame(height: barH, alignment: .bottom)
        }
        .frame(width: size.width * 0.96).frame(width: size.width, height: size.height)
    }

    /// デュアルゾーン：上に選んだ地域、下に 2 つめの地域（補足の色）
    func zones(_ size: CGSize, _ t: Texts, palette p: Palette) -> some View {
        let wide = size.width > size.height
        let label = max(13, min(size.width * 0.032, 28))
        // 横長では、右に地域の名前を置く幅をあける
        let s = min(size.height * (wide ? 0.4 : 0.22), size.width * (wide ? 0.82 : 0.96) / hmsEm)
        let other = TimeFormat.zoned(nowMs, second)
        var dim = p
        dim.digit = p.sub
        dim.separator = p.sub
        return VStack(alignment: .leading, spacing: size.height * 0.03) {
            zoneRow(t, Zone.city(primary), wide: wide, s: s, label: label, p)
            rule(p)
            zoneRow(texts(other), Zone.city(second), wide: wide, s: s, label: label, dim)
        }
        .frame(width: size.width * 0.96).frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func zoneRow(_ t: Texts, _ name: String, wide: Bool, s: CGFloat, label: CGFloat, _ p: Palette) -> some View {
        let text = Text(name).font(.system(size: label, weight: .semibold)).foregroundStyle(p.sub).lineLimit(1).minimumScaleFactor(0.5)
        if wide {
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                hms(t, s, p).fixedSize()
                text.frame(maxWidth: .infinity, alignment: .trailing)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) { text; hms(t, s, p) }
        }
    }
}
