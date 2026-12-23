import OnSecCore
import SwiftUI

/// リップシンク（docs/design/v10/lip.png の A）。カーソルが 0 を通る瞬間に 1 kHz のトーンを出す。
/// 画面をカメラ、トーンをマイクで収録し、トーンが聞こえた瞬間の指示値を読むと、それが音声と映像のずれになる。
struct LipSyncView: View {
    let time: TimeService
    let tone: ToneEngine
    let look: Appearance
    let insets: EdgeInsets
    let setRate: (TimecodeRate) -> Void
    let onClose: () -> Void

    var body: some View {
        let p = Palette(look)
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                ToolButton(title: L("時計", "Clock"), action: onClose)
                Text(L("リップシンク", "Lip sync")).foregroundStyle(p.sub)
                Spacer(minLength: 0)
                Picker(L("フレームレート", "Frame rate"), selection: Binding(get: { look.timecodeRate }, set: setRate)) {
                    ForEach(TimecodeRate.allCases, id: \.self) { Text($0.videoLabel).tag($0) }
                }
                .pickerStyle(.menu).tint(p.digit)
            }
            .font(.system(size: 15, weight: .medium))
            .frame(minHeight: 36)
            FrameView { f in
                let v = LipSync.offset(nowMs: time.now(at: f.target))
                VStack(spacing: 12) {
                    ruler(v, p)
                    ViewThatFits(in: .horizontal) {
                        HStack { early; Spacer(); frames(v, p); Spacer(); late }
                        VStack(spacing: 14) { frames(v, p); HStack { early; Spacer(); late } }
                    }
                    .foregroundStyle(p.sub)
                    footer(f, p)
                }
            }
        }
        .padding(insets)
        .contentShape(Rectangle())
        .onAppear { tone.lipSync = true }
        .onDisappear { tone.lipSync = false }
    }

    private var early: some View { Text(L("← 音声先行", "← Audio early")).font(.system(size: 17)).fixedSize() }
    private var late: some View { Text(L("音声遅延 →", "Audio late →")).font(.system(size: 17)).fixedSize() }

    private func frames(_ v: Double, _ p: Palette) -> some View {
        Text("\(LipSync.label(v * look.timecodeRate.fps / 1000, decimals: 1)) F ／ \(look.timecodeRate.videoLabel)")
            .font(.system(size: 24, weight: .semibold).monospacedDigit()).foregroundStyle(p.digit)
            .lineLimit(1).fixedSize()
            // 桁が変わっても両側の文字が動かないよう、幅を決めておく
            .frame(width: 230)
    }

    /// 読み取りの細かさの限界（画面の 1 コマ）と、音の出口。無線は遅れが端末の申告どおりとは限らないので知らせる
    private func footer(_ f: FrameClock, _ p: Palette) -> some View {
        VStack(spacing: 4) {
            Text(L("画面 \(f.hertz) Hz（分解能 \(String(format: "%.1f", f.interval * 1000)) ms）", "Screen \(f.hertz) Hz (\(String(format: "%.1f", f.interval * 1000)) ms steps)")
                + (tone.route.name.isEmpty ? "" : L("　出力 \(tone.route.name)", "  Output: \(tone.route.name)")))
                .foregroundStyle(p.sub)
            if let e = tone.error {
                Text(L("▲ トーンを出力できません（\(e)）", "▲ Cannot play the tone (\(e))")).foregroundStyle(p.warn)
            } else if tone.route.wireless {
                Text(L("▲ 無線出力は遅延が不定です。測定には内蔵スピーカーか有線を使用してください", "▲ Wireless output has unpredictable delay. Use the built-in speaker or a cable")).foregroundStyle(p.warn)
            }
        }
        .font(.system(size: 13).monospacedDigit())
        .multilineTextAlignment(.center)
    }

    private func ruler(_ v: Double, _ p: Palette) -> some View {
        Canvas { ctx, size in
            let wide = size.width >= 600
            // 両端の数字がはみ出さないだけの余白
            let pad: CGFloat = wide ? 30 : 8
            let y = size.height * 0.6
            func x(_ ms: Double) -> CGFloat { size.width / 2 + ms / 1000 * (size.width - pad * 2) }
            func line(_ ms: Double, _ top: CGFloat, _ bottom: CGFloat, _ w: CGFloat, _ c: Color) {
                ctx.fill(Path(CGRect(x: x(ms) - w / 2, y: top, width: w, height: bottom - top)), with: .color(c))
            }
            let tick = min(34, size.height * 0.14)
            for ms in stride(from: -500, through: 500, by: wide ? 10 : 20) where ms != 0 {
                let big = ms % 100 == 0
                line(Double(ms), y, y + tick * (big ? 1 : ms % 50 == 0 ? 0.65 : 0.35), big ? 2.5 : 1.2, big ? p.digit : p.sub)
                if big, wide || (ms % 200 == 0) {
                    ctx.draw(Text(LipSync.label(Double(ms))).font(.system(size: wide ? 17 : 14, weight: .semibold).monospacedDigit()).foregroundStyle(p.sub),
                             at: CGPoint(x: x(Double(ms)), y: y + tick + 20))
                }
            }
            line(0, y, y + tick, 5, p.stop)
            ctx.draw(Text("0").font(.system(size: wide ? 22 : 18, weight: .bold)).foregroundStyle(p.stop), at: CGPoint(x: x(0), y: y + tick + 20))
            let number = min(size.height * 0.24, size.width * 0.16)
            line(v, number * 1.35, y + tick * 0.8, 7, p.digit)
            let label = ctx.resolve(Text(LipSync.label(v.rounded(.towardZero))).font(.system(size: number, weight: .bold).monospacedDigit()).foregroundStyle(p.digit))
            let half = label.measure(in: size).width / 2
            ctx.draw(label, at: CGPoint(x: min(size.width - half, max(half, x(v))), y: number * 0.65))
        }
        .accessibilityElement()
        .accessibilityLabel(L("リップシンクのスケール。毎秒0でトーンが鳴ります", "Lip sync scale. A tone sounds at zero every second"))
    }
}
