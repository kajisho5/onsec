import Observation
import QuartzCore
import SwiftUI

/// 画面の描き替え 1 回ごとに「次のコマが画面に出る時刻」を知らせる。
/// iPhone の画面は 60 Hz の機種と 10〜120 Hz で変わる機種（ProMotion）があり、低電力モードや発熱でも変わる。
/// 決まった間隔を仮定せず、そのつど画面から読む
@MainActor
@Observable
final class FrameClock: NSObject {
    /// 次のコマが画面に出る時刻（CACurrentMediaTime と同じ時計の秒）。始まる前は nil
    private(set) var target: Double?
    /// いまのコマの間隔（秒）
    private(set) var interval = 1.0 / 60
    @ObservationIgnored private var link: CADisplayLink?

    /// いまの描き替えの回数（1 秒あたり）
    var hertz: Int { Int((1 / interval).rounded()) }

    func start() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        // いちばん速い描き替えを頼む。応じるかどうかは画面側が決める
        let top = Float(ScreenRate.max)
        l.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, top), maximum: top, preferred: top)
        l.add(to: .main, forMode: .common)
        link = l
    }

    /// link はこの型をつかんだままにするので、画面から消えるときに必ず止める
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        let step = l.targetTimestamp - l.timestamp
        if step > 0 { interval = step }
        target = l.targetTimestamp
    }
}

/// 画面の描き替えのたびに中身を描き直す。渡すのは、その絵が画面に出る時刻
struct FrameView<Content: View>: View {
    @State private var clock = FrameClock()
    @ViewBuilder let content: (FrameClock) -> Content

    var body: some View {
        content(clock)
            .onAppear { clock.start() }
            .onDisappear { clock.stop() }
    }
}
