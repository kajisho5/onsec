import OnSecCore
import SwiftUI

/// ストップウォッチの画面（見本：docs/design/v8 の C）。主役は経過時間。その下に、押した時刻を同期した時刻で並べる。
/// - iPhone：全画面。時計とは画面を切り替えて使う。上に今の時刻を小さく出す
/// - iPad など広い画面：時計の横（縦向きでは下）に並べる
struct StopwatchView: View {
    let store: StopwatchStore
    let time: TimeService
    let zone: TimeZone
    let look: Appearance
    let metrics: DigitMetrics
    /// 全画面で出しているか（false なら時計と並んでいる）
    let fullScreen: Bool
    let insets: EdgeInsets
    let battery: BatteryReading?
    let onClose: () -> Void

    @State private var confirmReset = false

    var body: some View {
        let palette = Palette(look)
        VStack(spacing: 0) {
            topRow(palette)
            GeometryReader { geo in
                if geo.size.width >= 600, geo.size.width > geo.size.height {
                    // 横長：左に経過時間とボタン、右に記録
                    HStack(spacing: 32) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            elapsed(width: geo.size.width * 0.62, height: geo.size.height - 80, palette)
                            Spacer(minLength: 0)
                            buttons
                        }
                        .frame(width: geo.size.width * 0.62)
                        records(palette)
                    }
                } else {
                    VStack(spacing: 16) {
                        elapsed(width: geo.size.width, height: geo.size.height * 0.4, palette)
                            .padding(.top, fullScreen ? geo.size.height * 0.06 : 8)
                        records(palette)
                        buttons
                    }
                }
            }
            .padding(.top, 8)
            warning(palette)
        }
        .padding(insets)
        .contentShape(Rectangle())
        .alert(L("ラップを消去してリセットしますか？", "Clear the record and reset to 0?"), isPresented: $confirmReset) {
            Button(L("リセット", "Reset"), role: .destructive) { store.reset() }
            Button(L("キャンセル", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("消去したラップは復元できません", "The lap times cannot be restored."))
        }
    }

    // MARK: 上の行

    private func topRow(_ p: Palette) -> some View {
        HStack(spacing: 14) {
            if fullScreen { ToolButton(title: L("時計", "Clock"), action: onClose) }
            state(p)
            Spacer(minLength: 0)
            if fullScreen {
                if let b = battery {
                    HStack(spacing: 6) {
                        if b.isLow { Text("▲") }
                        BatteryBadge(reading: b, color: b.isLow ? p.warn : p.sub)
                    }
                    .foregroundStyle(b.isLow ? p.warn : p.sub)
                }
                TimelineView(ClockSchedule(shiftMs: time.shiftFromDeviceClock(), animating: false)) { _ in
                    Text(TimeFormat.timeLabel(TimeFormat.zoned(time.now(), zone), look.hourFormat))
                        .foregroundStyle(p.digit)
                }
                .accessibilityLabel(L("現在時刻", "Current time"))
            } else {
                ToolButton(title: L("閉じる", "Close"), action: onClose)
            }
        }
        .font(.system(size: 15, weight: .medium).monospacedDigit())
        .lineLimit(1)
        .frame(minHeight: 36)
    }

    /// 計っているか止まっているかを、形と文で出す
    @ViewBuilder
    private func state(_ p: Palette) -> some View {
        if store.watch.isRunning {
            HStack(spacing: 7) {
                Triangle().rotation(.degrees(90)).fill(p.digit).frame(width: 11, height: 11)
                Text(L("RUN", "Running")).foregroundStyle(p.digit)
            }
            .accessibilityElement(children: .combine)
        } else if !store.watch.isEmpty {
            HStack(spacing: 7) {
                HStack(spacing: 3) {
                    Rectangle().frame(width: 3.5, height: 11)
                    Rectangle().frame(width: 3.5, height: 11)
                }
                Text(L("STOP", "Stopped"))
            }
            .foregroundStyle(p.sub)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: 経過時間

    private func elapsed(width: Double, height: Double, _ p: Palette) -> some View {
        let running = store.watch.isRunning
        return TimelineView(.animation(paused: !running)) { _ in
            let s = Stopwatch.elapsedLabel(store.elapsed())
            // 10 分を超えても数字の大きさが変わらないよう、「00:00.00」の幅を最小にして大きさを決める
            let digits = max(6, s.count(where: \.isNumber))
            let marks = s.count - s.count(where: \.isNumber)
            let em = Double(digits) * metrics.digitEm + Double(marks) * metrics.sepEm
            let size = max(20, min(width * 0.98 / em, height))
            HStack(spacing: 0) {
                ForEach(Array(s.enumerated()), id: \.offset) { _, c in cell(c, size, p, dim: !running) }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("経過時間 \(s)", "Elapsed \(s)"))
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    /// 1文字。数字は同じ幅の枠に置く。「.」は書体によって見えないことがあるので、丸を描く（スタジオと同じ）
    @ViewBuilder
    private func cell(_ c: Character, _ size: Double, _ p: Palette, dim: Bool) -> some View {
        let shift = DigitCell.baselineShift(metrics, size)
        if c == "." {
            // 丸の下端を、数字の基準線にそろえる
            Circle().fill(dim ? p.sub : p.separator)
                .frame(width: size * 0.13, height: size * 0.13)
                .frame(width: metrics.sepEm * size, height: size, alignment: .top)
                .offset(y: metrics.baselineEm * size - size * 0.13)
        } else {
            Text(String(c))
                .font(Font(FontRegistry.shared.font(look.font, weight: c == ":" ? 400 : look.weight, size: size)))
                .foregroundStyle(dim ? p.sub : c == ":" ? p.separator : p.digit)
                .fixedSize()
                .frame(width: (c == ":" ? metrics.sepEm : metrics.digitEm) * size, height: size)
                .offset(y: shift)
        }
    }

    // MARK: 記録

    private func records(_ p: Palette) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(store.watch.marks.enumerated()), id: \.offset) { i, m in
                        row(m, p).id(i)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // 新しい記録がいつも見えるようにする
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onChange(of: store.watch.marks.count) { _, n in
                if n > 0 { proxy.scrollTo(n - 1, anchor: .bottom) }
            }
        }
        .frame(maxWidth: 520)
    }

    private func row(_ m: Stopwatch.Mark, _ p: Palette) -> some View {
        let name = switch m.kind {
        case .start: L("スタート", "Start")
        case .lap: L("ラップ", "Lap")
        case .stop: L("ストップ", "Stop")
        }
        return HStack(spacing: 10) {
            Text(name).foregroundStyle(p.sub)
            Spacer(minLength: 0)
            // 時刻を合わせられていないときに押した記録には ▲ を付ける
            if !m.trusted { Text("▲").foregroundStyle(p.warn).accessibilityLabel(L("未同期時の記録", "Recorded while not synced")) }
            Text(Stopwatch.clockLabel(m.clockMs, zone, look.hourFormat)).foregroundStyle(p.digit)
            Text(m.splitMs.map { Stopwatch.elapsedLabel($0, digits: 1) } ?? "")
                .foregroundStyle(p.sub)
                .frame(width: 78, alignment: .trailing)
        }
        .font(.system(size: 17).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    // MARK: ボタン

    private var buttons: some View {
        HStack(spacing: 12) {
            if store.watch.isRunning {
                WideButton(title: L("ラップ", "Lap")) { store.lap() }
                WideButton(title: L("ストップ", "Stop")) { store.startOrStop() }
            } else {
                WideButton(title: L("リセット", "Reset")) {
                    if store.watch.hasLaps { confirmReset = true } else { store.reset() }
                }
                .disabled(store.watch.isEmpty)
                WideButton(title: L("スタート", "Start"), filled: true) { store.startOrStop() }
            }
        }
        .frame(maxWidth: 520)
    }

    /// ▲（注意）と ■（未同期）の行は、ストップウォッチの画面でも隠さない（並べているときは時計の側に出る）
    @ViewBuilder
    private func warning(_ p: Palette) -> some View {
        if fullScreen {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let s = StatusText.make(time.status(), compact: true, lastSync: nil, syncing: time.syncing)
                if s.level != .ok {
                    let color = s.level == .warn ? p.warn : p.stop
                    HStack(spacing: 10) {
                        StatusMark(level: s.level, color: color)
                        Text(s.text).lineLimit(2)
                        Spacer(minLength: 0)
                        ToolButton(title: L("再同期", "Sync now")) { time.sync() }.disabled(time.syncing)
                    }
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(color)
                    .padding(.top, 12)
                }
            }
        }
    }
}

/// 押しまちがえにくい大きさのボタン（高さ 52）
private struct WideButton: View {
    let title: String
    var filled = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(filled ? UI.bg : UI.text)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(filled ? UI.text : UI.bg, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(filled ? UI.text : UI.button, lineWidth: 1))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
