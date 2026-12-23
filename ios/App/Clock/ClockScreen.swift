import OnSecCore
import SwiftUI
import UIKit

/// 時計の画面（Web の web/src/main.ts と clockView.ts の役目）。
/// ふだんは時計だけ。タップすると日付・地域・電池・同期の1行と、下に並ぶ操作が出て、4秒で消える。
/// ▲（注意）と ■（未同期）の同期の行と、電池が少ないときの知らせは、隠さずに出し続ける。
struct ClockScreen: View {
    let time: TimeService
    let zones: ZoneStore
    let store: AppearanceStore
    let battery: BatteryMonitor
    let stopwatch: StopwatchStore
    let tone: ToneEngine
    let orientation: OrientationLock

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var idle = true
    @State private var idleTask: Task<Void, Never>?
    @State private var panelOpen = false
    @State private var lipSync = false
    @State private var metrics = DigitMetrics.fallback
    @State private var metricsKey = ""
    @State private var note: String?
    @State private var floatBusy = false
    @AppStorage(BatterySetting.key) private var batteryAlways = false

    private static let idleSeconds: Double = 4

    var body: some View {
        let look = store.appearance.rendered
        // カメラ部分（Dynamic Island）や角の丸みの幅は、安全な領域を無視する前の外側で読む
        // （ignoresSafeArea の内側の GeometryReader では、いつも 0 になる）
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            GeometryReader { geo in
                // 広い画面（iPad、開いた折りたたみ）では、時計とストップウォッチを並べる。狭い画面では切り替える
                let roomy = min(geo.size.width, geo.size.height) >= OrientationLock.rotateMaxSide
                let watchOpen = stopwatch.isOpen && !panelOpen
                if lipSync {
                    lipSyncPage(look: look, safe: safe)
                        // 折り目があるときは、スケールが折り目をまたがないよう 1 つ目の面に収める
                        .frame(
                            maxWidth: Fold.read(geo).flatMap { $0.stacked ? nil : $0.frame.minX },
                            maxHeight: Fold.read(geo).flatMap { $0.stacked ? $0.frame.minY : nil }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if let fold = Fold.read(geo) {
                    folded(fold, look: look, size: geo.size, safe: safe)
                } else if watchOpen && !roomy {
                    stopwatchPage(look: look, safe: safe)
                        .transition(.move(edge: .trailing))
                } else if watchOpen {
                    withStopwatch(look: look, size: geo.size, safe: safe)
                } else if panelOpen {
                    // 時計はいつも見えたまま。設定は下の帯で、選んだものがその場で時計に出る
                    let band = Self.bandHeight(geo.size, safe: safe)
                    VStack(spacing: 0) {
                        stage(look: look, size: CGSize(width: geo.size.width, height: geo.size.height - band), safe: safe, bottomPanel: true)
                            .frame(height: geo.size.height - band)
                            .clipped()
                        panel(short: Self.isShort(geo.size), safe: safe).frame(height: band)
                    }
                } else {
                    stage(look: look, size: geo.size, safe: safe, bottomPanel: false)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: stopwatch.isOpen)
            // キーボードのぶんは縮める（色の番号の欄がキーボードの下に隠れないように）
            .ignoresSafeArea(.container)
        }
        .background(
            BackgroundLayer(look: look, now: { time.now() }, onNote: { s in Task { @MainActor in showNote(s) } })
                .ignoresSafeArea()
        )
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            tone.refresh()
            remeasure(look)
            #if DEBUG
            debugReports()
            if DebugHarness.open == "lipsync" { lipSync = true } else if DebugHarness.open == "chrome" { idle = false } else if DebugHarness.open != nil { panelOpen = true }
            #endif
        }
        .onChange(of: "\(look.font)|\(look.weight)") { remeasure(store.appearance.rendered) }
        .onChange(of: time.revision) { sendFloat() }
        .onChange(of: look) { sendFloat() }
        .onChange(of: zones.zone) { sendFloat() }
    }

    private func panel(short: Bool, safe: EdgeInsets) -> some View {
        AppearancePanel(
            store: store, zones: zones, tone: tone, short: short,
            insets: EdgeInsets(top: 0, leading: max(20, safe.leading), bottom: safe.bottom, trailing: max(20, safe.trailing)),
            onLipSync: {
                panelOpen = false
                lipSync = true
            },
            onClose: { panelOpen = false }
        )
    }

    /// 横向きの iPhone のように背が低い画面か（設定の見本を横に送る1段にする）
    private static func isShort(_ size: CGSize) -> Bool { size.height < 520 }

    /// 設定の帯の高さ。キーボードが出て時計を置く高さが残らないときは、全部を帯に使う
    private static func bandHeight(_ size: CGSize, safe: EdgeInsets) -> CGFloat {
        if size.height < 300 { return size.height }
        if isShort(size) { return min(200 + safe.bottom, size.height * 0.56) }
        return size.height * 0.45
    }

    private func lipSyncPage(look: Appearance, safe: EdgeInsets) -> some View {
        let side = max(20, safe.leading, safe.trailing)
        return LipSyncView(
            time: time, tone: tone, look: look,
            insets: EdgeInsets(top: max(16, safe.top), leading: side, bottom: max(16, safe.bottom), trailing: side),
            setRate: { r in
                var a = store.appearance
                a.timecodeRate = r
                store.set(a)
            },
            onClose: { lipSync = false }
        )
        .overlay(alignment: .topTrailing) { PipHost().frame(width: 2, height: 2).opacity(0.01).allowsHitTesting(false) }
    }

    // MARK: ストップウォッチ

    private func openStopwatch(_ open: Bool) {
        stopwatch.isOpen = open
        idleTask?.cancel()
        idle = true
    }

    /// 狭い画面（iPhone）：全画面のストップウォッチ。右へ払うか「時計にもどる」で時計に戻る
    private func stopwatchPage(look: Appearance, safe: EdgeInsets) -> some View {
        let side = max(20, safe.leading, safe.trailing)
        let b = battery.reading.flatMap { $0.isLow || batteryAlways ? $0 : nil }
        return StopwatchView(
            store: stopwatch, time: time, zone: zones.zone, look: look, metrics: metrics, fullScreen: true,
            insets: EdgeInsets(top: max(16, safe.top), leading: side, bottom: max(20, safe.bottom), trailing: side),
            battery: b, onClose: { openStopwatch(false) }
        )
        // 小窓の元になる層は、いつも画面の中に置いておく
        .overlay(alignment: .topTrailing) { PipHost().frame(width: 2, height: 2).opacity(0.01).allowsHitTesting(false) }
        .simultaneousGesture(swipe { dx in if dx > 0 { openStopwatch(false) } })
    }

    /// 広い画面：時計が 2/3、ストップウォッチが 1/3。横向きは右、縦向きは下に置く
    private func withStopwatch(look: Appearance, size: CGSize, safe: EdgeInsets) -> some View {
        let side = size.width > size.height
        let paneSize = side
            ? CGSize(width: size.width / 3, height: size.height)
            : CGSize(width: size.width, height: size.height * 0.38)
        let clockSize = side
            ? CGSize(width: size.width - paneSize.width, height: size.height)
            : CGSize(width: size.width, height: size.height - paneSize.height)
        let clockSafe = EdgeInsets(
            top: safe.top, leading: safe.leading, bottom: side ? safe.bottom : 0, trailing: side ? 0 : safe.trailing
        )
        let clock = stage(look: look, size: clockSize, safe: clockSafe, bottomPanel: !side)
            .frame(width: clockSize.width, height: clockSize.height)
        let pane = stopwatchPane(look: look, safe: EdgeInsets(
            top: side ? safe.top : 0, leading: side ? 0 : safe.leading, bottom: safe.bottom, trailing: safe.trailing
        ))
        .frame(width: paneSize.width, height: paneSize.height)
        .overlay(alignment: side ? .leading : .top) {
            Rectangle().fill(Palette(look).sub.opacity(0.35)).frame(width: side ? 1 : nil, height: side ? nil : 1)
        }
        return Group {
            if side {
                HStack(spacing: 0) { clock; pane }
            } else {
                VStack(spacing: 0) { clock; pane }
            }
        }
    }

    /// 時計と並べるストップウォッチ
    private func stopwatchPane(look: Appearance, safe: EdgeInsets) -> some View {
        StopwatchView(
            store: stopwatch, time: time, zone: zones.zone, look: look, metrics: metrics, fullScreen: false,
            insets: EdgeInsets(top: max(20, safe.top), leading: max(24, safe.leading), bottom: max(24, safe.bottom), trailing: max(24, safe.trailing)),
            battery: nil, onClose: { openStopwatch(false) }
        )
    }

    /// 横に払う動き。縦に払ったとき（記録の一覧を送るとき）は何もしない
    private func swipe(_ done: @escaping (Double) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 40).onEnded { v in
            let dx = v.translation.width, dy = v.translation.height
            if abs(dx) > 80, abs(dx) > abs(dy) * 2 { done(dx) }
        }
    }

    // MARK: 半分だけ開いた折りたたみ

    /// 折り目で画面が2つに分かれているとき。1つ目（上か左）にデジタル、2つ目（下か右）にアナログを置く。
    /// 見た目の設定を開いているあいだは、2つ目にパネルを置く。折り目の帯には何も置かない
    private func folded(_ fold: Fold, look: Appearance, size: CGSize, safe: EdgeInsets) -> some View {
        let first = fold.stacked
            ? CGSize(width: size.width, height: fold.frame.minY)
            : CGSize(width: fold.frame.minX, height: size.height)
        let second = fold.stacked
            ? CGSize(width: size.width, height: size.height - fold.frame.maxY)
            : CGSize(width: size.width - fold.frame.maxX, height: size.height)
        // 1つ目の面は、折り目の側には角の丸みもカメラもない
        let firstSafe = EdgeInsets(
            top: safe.top, leading: safe.leading,
            bottom: fold.stacked ? 0 : safe.bottom, trailing: fold.stacked ? safe.trailing : 0
        )
        let secondSafe = EdgeInsets(
            top: fold.stacked ? 0 : safe.top, leading: fold.stacked ? safe.leading : 0,
            bottom: safe.bottom, trailing: safe.trailing
        )
        // 1つ目の面はデジタル（スタジオを選んでいるときはスタジオのまま）
        var upperLook = look
        if upperLook.display == .analog { upperLook.display = .digital }
        let upper = stage(look: upperLook, size: first, safe: firstSafe, bottomPanel: true, foldedPane: true)
            .frame(width: first.width, height: first.height)
        let gap = Color.clear.frame(width: fold.stacked ? nil : fold.frame.width, height: fold.stacked ? fold.frame.height : nil)
        let lower = Group {
            if panelOpen {
                panel(short: Self.isShort(second), safe: secondSafe)
            } else if stopwatch.isOpen {
                stopwatchPane(look: look, safe: secondSafe)
            } else {
                analogPane(look: look, safe: secondSafe)
            }
        }
        .frame(width: second.width, height: second.height)
        return Group {
            if fold.stacked {
                VStack(spacing: 0) { upper; gap; lower }
            } else {
                HStack(spacing: 0) { upper; gap; lower }
            }
        }
    }

    /// 折りたたみの2つ目の面に置くアナログ時計
    private func analogPane(look: Appearance, safe: EdgeInsets) -> some View {
        let schedule = ClockSchedule(
            shiftMs: time.shiftFromDeviceClock() + ScreenRate.leadMs, animating: false
        )
        return TimelineView(schedule) { _ in
            everyFrame(look.secondMotion == .sweep, now: time.now() + ScreenRate.leadMs) { now in
                let parts = TimeFormat.zoned(now, zones.zone)
                AnalogClock(
                    face: AnalogFaceDef.find(look.analogFace), look: look,
                    time: AnalogTime(
                        parts: parts, ms: now.rounded(.down).truncatingRemainder(dividingBy: 1000),
                        motion: look.secondMotion, hourFormat: look.hourFormat, trustSeconds: time.status() != .unsynced
                    )
                )
                .padding(EdgeInsets(top: max(20, safe.top), leading: max(20, safe.leading), bottom: max(20, safe.bottom), trailing: max(20, safe.trailing)))
                .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { toggleChrome() }
    }

    // MARK: 時計の面

    /// 時計は面いっぱいに置き、日付や操作はその上に重ねて出す。操作を出しているあいだだけ、時計を縮めて場所をあける。
    /// ▲（注意）と ■（未同期）の行は隠さないので、いつもその場所をあける
    private func stage(look: Appearance, size: CGSize, safe: EdgeInsets, bottomPanel: Bool, foldedPane: Bool = false) -> some View {
        let palette = Palette(look)
        // 2列2段のボタンと2行の日付にするのは、縦向きの iPhone の幅だけ
        let narrow = size.width <= 520
        let side = narrow ? 16 : 32.0
        // 左右の余白はそろえる。片側だけにカメラ部分がある画面（折りたたみを閉じたときの外側の画面）でも、時計が真ん中に来る
        let sideBoth = max(side, safe.leading, safe.trailing)
        let top = max(12, safe.top)
        // 横向きの iPhone は上下とも端に近づける（ホームの線は隠してある）。縦向きは角の丸みとカメラ部分をよける
        let bottom = bottomPanel ? 12 : size.height > size.width ? max(12, safe.bottom) : max(12, safe.top)
        let chrome = !idle && !panelOpen
        let showTools = chrome
        let canRotate = min(size.width, size.height) < OrientationLock.rotateMaxSide && !foldedPane
        let schedule = ClockSchedule(
            shiftMs: time.shiftFromDeviceClock() + ScreenRate.leadMs,
            animating: look.display == .digital && !(reduceMotion || look.transition == .instant),
            fps: ScreenRate.max
        )
        return ZStack(alignment: .topTrailing) {
            // ここは 1 秒に 1 回（と数字が動く間）だけ描き直す。毎コマ動く文字盤は、clockFace の中だけを毎コマ描き直す
            TimelineView(schedule) { _ in
                let now = time.now() + ScreenRate.leadMs
                let zone = zones.zone
                let parts = TimeFormat.zoned(now, zone)
                let st = time.status()
                let lastSync = time.lastSyncAt().map { TimeFormat.timeLabel(TimeFormat.zoned($0, zone), look.hourFormat) }
                let status = StatusText.make(st, compact: narrow, lastSync: lastSync, syncing: time.syncing)
                let alert = status.level != .ok
                VStack(spacing: 0) {
                    GeometryReader { face in
                        let scale = chrome ? chromeScale(look: look, face: face.size, screen: size, parts: parts, narrow: narrow) : 1
                        clockFace(look: look, face: face.size, screen: size, now: now, parts: parts, zone: zone, trust: st != .unsynced)
                            .scaleEffect(scale)
                            .offset(y: chrome ? (Self.topBarHeight(narrow) - Self.toolsHeight(narrow)) / 2 : 0)
                    }
                    if alert { statusLine(status, palette: palette, narrow: narrow).padding(.bottom, chrome ? Self.toolsHeight(narrow) : 0) }
                }
                .overlay(alignment: .top) {
                    topBar(parts: parts, zone: zone, now: now, status: alert ? nil : status, palette: palette, narrow: narrow)
                        .opacity(chrome ? 1 : 0)
                        .accessibilityHidden(!chrome)
                }
                .padding(EdgeInsets(top: top, leading: sideBoth, bottom: bottom, trailing: sideBoth))
            }
            .contentShape(Rectangle())
            .onTapGesture { toggleChrome() }
            // 狭い画面では、左へ払うとストップウォッチに切り替わる
            .simultaneousGesture(swipe { dx in
                if dx < 0, !panelOpen, !foldedPane, !stopwatch.isOpen, min(size.width, size.height) < OrientationLock.rotateMaxSide { openStopwatch(true) }
            })

            tools(narrow: narrow, canRotate: canRotate)
                .frame(maxWidth: 820)
                .padding(.horizontal, sideBoth)
                .padding(.bottom, max(bottom, bottomPanel ? 0 : safe.bottom))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .opacity(showTools ? 1 : 0)
                .allowsHitTesting(showTools)
                .accessibilityHidden(!showTools)

            if let r = battery.reading, idle, !panelOpen, r.isLow || batteryAlways {
                lowBattery(r, palette: palette)
                    .padding(.top, safe.top + 14)
                    .padding(.trailing, safe.trailing + 18)
                    .allowsHitTesting(false)
            }
            if let note {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(UI.text)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(UI.bg, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(UI.line))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, bottom + 12 + (showTools ? Self.toolsHeight(narrow) : 0))
                    .padding(.horizontal, 16)
            }
            PipHost().frame(width: 2, height: 2).opacity(0.01).allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: idle)
    }

    /// 操作を出しているあいだの、上の日付の行と下のボタンの高さ（すきまを含む）
    private static func topBarHeight(_ narrow: Bool) -> CGFloat { narrow ? 56 : 36 }
    private static func toolsHeight(_ narrow: Bool) -> CGFloat { narrow ? 2 * ChromeButton.height + 22 : ChromeButton.height + 14 }

    /// 操作を出しているあいだ、時計が上下の行と重ならない大きさまで縮める割合。もともと重ならないときは 1
    private func chromeScale(look: Appearance, face: CGSize, screen: CGSize, parts: TimeParts, narrow: Bool) -> CGFloat {
        let free = face.height - Self.topBarHeight(narrow) - Self.toolsHeight(narrow)
        let used: CGFloat
        switch look.display {
        case .analog: used = min(face.width, face.height)
        case .studio:
            switch look.studioFace {
            case .ring, .led: used = min(face.width, face.height)
            case .dual, .backtime, .zones: used = face.height * 0.95
            case .bar: used = face.height * 0.8
            case .timecode: used = face.height > face.width * DigitalLayout.portraitRatio ? face.height : face.height * 0.6
            }
        case .digital:
            guard let l = digitalLayout(look: look, face: face, screen: screen, parts: parts) else { return 1 }
            used = l.portrait ? l.size + l.hmSize + l.gap : l.size
        }
        guard used > 0, free > 0 else { return 1 }
        return min(1, free / used)
    }

    private func digitalLayout(look: Appearance, face: CGSize, screen: CGSize, parts: TimeParts) -> DigitalLayout? {
        // 12時間表示は、時が1桁でも2桁ぶんの幅で大きさを決める（1時〜9時台だけ数字が大きくなるのを防ぐ）
        let hd = look.hourFormat == .h24 ? TimeFormat.digits(parts, look.hourFormat).hourDigits : 2
        return DigitalLayout.fit(
            // 数字は枠の 9 割に収めるが、カメラ部分や角の丸みをよけた幅も超えない
            rootWidth: min(screen.width, face.width / 0.9), rootHeight: screen.height, faceHeight: face.height,
            digitEm: metrics.digitEm, sepEm: metrics.sepEm, hourFormat: look.hourFormat, hourDigits: hd, compact: false
        )
    }

    /// 時計の絵（デジタル・アナログ・スタジオ）
    @ViewBuilder
    private func clockFace(look: Appearance, face: CGSize, screen: CGSize, now: Double, parts: TimeParts, zone: TimeZone, trust: Bool) -> some View {
        let spoken = "\(Zone.label(zone, at: Date(timeIntervalSince1970: now / 1000))) \(TimeFormat.spoken(parts, look.hourFormat))"
        let busy = look.effect.id != "none" && EffectSupport.available
        switch look.display {
        case .studio:
            everyFrame(look.studioMoves, now: now) { t in
                StudioClock(nowMs: t, parts: TimeFormat.zoned(t, zone), look: look, trustSeconds: trust, metrics: metrics, primary: zone, second: zones.second)
            }
                .frame(width: face.width, height: face.height)
                .background { if busy, look.studioFace == .ring || look.studioFace == .led { calm(look) } }
                .accessibilityElement()
                .accessibilityLabel(spoken)
        case .analog:
            everyFrame(look.secondMotion == .sweep, now: now) { t in
                AnalogClock(
                    face: AnalogFaceDef.find(look.analogFace), look: look,
                    time: AnalogTime(
                        parts: TimeFormat.zoned(t, zone), ms: t.rounded(.down).truncatingRemainder(dividingBy: 1000),
                        motion: look.secondMotion, hourFormat: look.hourFormat, trustSeconds: trust
                    )
                )
            }
            .frame(width: face.width, height: face.height)
            .background { if busy { calm(look) } }
            .accessibilityElement()
            .accessibilityLabel(spoken)
        case .digital:
            if let layout = digitalLayout(look: look, face: face, screen: screen, parts: parts) {
                DigitalClock(nowMs: now, zone: zone, look: look, metrics: metrics, layout: layout, reduceMotion: reduceMotion)
                    .frame(width: face.width, height: face.height)
                    .accessibilityLabel(spoken)
            }
        }
    }

    /// moving のときは毎コマ、その絵が画面に出る時刻で描く。そうでないときは now のまま
    @ViewBuilder
    private func everyFrame<C: View>(_ moving: Bool, now: Double, @ViewBuilder _ content: @escaping (Double) -> C) -> some View {
        if moving {
            FrameView { f in content(time.now(at: f.target)) }
        } else {
            content(now)
        }
    }

    /// 文字盤の内側だけ、背景の動きを薄くする（針や点と重なって読みにくくならないように）
    private func calm(_ look: Appearance) -> some View {
        Circle().fill(Color(hex: look.backgroundColor).opacity(0.7))
    }

    /// 日付・地域・電池と、同期の1行（▲ と ■ のときは下の行に出すので、ここには出さない）
    private func topBar(parts: TimeParts, zone: TimeZone, now: Double, status: StatusText?, palette: Palette, narrow: Bool) -> some View {
        let first = HStack(spacing: 14) {
            Text(TimeFormat.dateLabel(parts)).foregroundStyle(palette.digit)
            Text(Zone.label(zone, at: Date(timeIntervalSince1970: now / 1000)))
            if let r = battery.reading {
                BatteryBadge(reading: r, color: r.isLow ? palette.warn : palette.sub)
            }
        }
        let second = HStack(spacing: 8) {
            if let status {
                StatusMark(level: status.level, color: palette.sub)
                Text(status.text)
                if !narrow, !status.right.isEmpty { Text(status.right).padding(.leading, 6) }
            }
        }
        return Group {
            if narrow {
                VStack(alignment: .leading, spacing: 6) { first; second }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack { first; Spacer(minLength: 16); second }
            }
        }
        .font(.system(size: narrow ? 14 : 15).monospacedDigit())
        .foregroundStyle(palette.sub)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func statusLine(_ s: StatusText, palette: Palette, narrow: Bool) -> some View {
        let color = s.level == .warn ? palette.warn : s.level == .stop ? palette.stop : palette.sub
        return HStack(spacing: 10) {
            StatusMark(level: s.level, color: color)
            Text(s.text).lineLimit(narrow ? 2 : 1)
            Spacer(minLength: 0)
            if !s.right.isEmpty { Text(s.right).lineLimit(1) }
            ToolButton(title: L("再同期", "Sync now"), small: false) { time.sync() }
                .disabled(time.syncing)
        }
        .font(.system(size: narrow ? 13 : 15).monospacedDigit())
        .foregroundStyle(color)
        .frame(minHeight: 36)
    }

    /// 下に並べる操作。横長は1列、縦長の iPhone は2列2段
    private func tools(narrow: Bool, canRotate: Bool) -> some View {
        let look = ChromeButton(title: L("表示設定", "Display"), symbol: "paintbrush") {
            idleTask?.cancel()
            idle = true
            panelOpen = true
        }
        let watch = ChromeButton(title: L("ストップウォッチ", "Stopwatch"), symbol: "stopwatch") { openStopwatch(true) }
        let float = ChromeButton(title: L("フロート", "Float"), symbol: "pip.enter") { toggleFloat() }
        let landscape = orientation.current == .landscape
        let turn = ChromeButton(
            title: landscape ? L("縦向き", "Portrait") : L("横向き", "Landscape"),
            symbol: landscape ? "rectangle.portrait" : "rectangle"
        ) {
            orientation.set(landscape ? .portrait : .landscape)
            hideSoon()
        }
        let hasWatch = !stopwatch.isOpen, hasFloat = ClockPip.shared.isSupported, hasTurn = orientation.isAvailable && canRotate
        return Group {
            if narrow {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 8) {
                    look
                    if hasWatch { watch }
                    if hasFloat { float.disabled(floatBusy) }
                    if hasTurn { turn }
                }
            } else {
                HStack(spacing: 10) {
                    look
                    if hasWatch { watch }
                    if hasFloat { float.disabled(floatBusy) }
                    if hasTurn { turn }
                }
            }
        }
    }

    /// 右上の電池。少ないときは注意の色と ▲。「常に出す」のときは、ふだんは補足の色で控えめに出す
    private func lowBattery(_ r: BatteryReading, palette: Palette) -> some View {
        let color = r.isLow ? palette.warn : palette.sub
        return HStack(spacing: 6) {
            if r.isLow { Text("▲").font(.system(size: 13.5)) }
            BatteryBadge(reading: r, color: color, showPercent: false)
            Text(r.isLow ? L("バッテリー \(r.percent)%", "Battery \(r.percent)%") : "\(r.percent)%")
        }
        .font(.system(size: 15, weight: r.isLow ? .semibold : .regular).monospacedDigit())
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    // MARK: 動き

    private func toggleChrome() {
        // 設定を開いているあいだは、日付や操作を出さない
        guard !panelOpen else { return }
        if idle {
            idle = false
            hideSoon()
        } else {
            idleTask?.cancel()
            idle = true
        }
    }

    private func hideSoon() {
        idleTask?.cancel()
        idleTask = Task {
            try? await Task.sleep(for: .seconds(Self.idleSeconds))
            // VoiceOver で操作しているあいだは、ボタンにたどり着く前に消えないよう、出したままにする（時計をもう一度タップすると消える）
            if !Task.isCancelled, !panelOpen, !UIAccessibility.isVoiceOverRunning { idle = true }
        }
    }

    private func remeasure(_ a: Appearance) {
        let key = "\(a.font)|\(a.weight)"
        guard key != metricsKey else { return }
        metricsKey = key
        metrics = DigitMetrics.measure(a.font, weight: a.weight)
    }

    private func showNote(_ s: String) {
        #if DEBUG
        if DebugHarness.hideNotes { return }
        #endif
        note = s
        Task {
            try? await Task.sleep(for: .seconds(8))
            if note == s { note = nil }
        }
    }

    #if DEBUG
    /// 開いて 4 秒後と 10 秒後に画面の状態を記録する。小窓の確認では 8 秒後に「フロート表示」を押す
    private func debugReports() {
        Task {
            for wait in [4.0, 6.0] {
                try? await Task.sleep(for: .seconds(wait))
                let a = store.appearance
                let parts = TimeFormat.zoned(time.now(), zones.zone)
                let st = StatusText.make(time.status(), compact: false, lastSync: nil, syncing: false)
                DebugHarness.report(status: st, synced: time.estimate != nil, face: TimeFormat.timeLabel(parts, a.hourFormat), font: a.font.label)
                if wait == 4, DebugHarness.floatTest {
                    Task {
                        try? await Task.sleep(for: .seconds(4))
                        DebugHarness.log("float-button: \(ClockPip.shared.isSupported ? "found" : "missing")")
                        if ClockPip.shared.isSupported { toggleFloat() }
                    }
                }
            }
        }
    }
    #endif

    // MARK: フロート表示

    @State private var glyphs: ClockPip.Glyphs?
    @State private var analogLayers: ClockPip.AnalogLayers?

    private func floatParams() -> ClockPip.Params {
        let a = store.appearance.rendered
        let key = ClockPip.Glyphs.key(a)
        if glyphs?.key != key { glyphs = ClockPip.Glyphs.make(a) }
        if a.display == .analog, analogLayers?.key != ClockPip.AnalogLayers.key(a) { analogLayers = ClockPip.AnalogLayers.make(a) }
        let s = time.snapshot()
        let p = Palette(a)
        return ClockPip.Params(
            nowMs: s.nowMs, synced: s.synced, attempted: s.attempted, errorMs: s.errorMs, syncAgeMs: s.syncAgeMs,
            digit: UIColor(p.digit), separator: UIColor(p.separator), sub: UIColor(p.sub), warn: UIColor(p.warn),
            stop: UIColor(p.stop), bg: UIColor(p.bg), weight: a.weight,
            // スタジオの小窓は、同じ色と書体のデジタルに、秒の下の桁を付けて出す
            display: a.display == .studio ? DisplayMode.digital.rawValue : a.display.rawValue, hourFormat: a.hourFormat.rawValue, timeZone: zones.zone,
            analogKey: analogLayers?.key ?? "", analog: analogLayers, glyphsKey: key, glyphs: glyphs,
            fractionDigits: a.display == .studio && a.studioFace.hasFraction ? a.msDigits : 0,
            timecode: a.display == .studio && a.studioFace.showsTimecode ? a.timecodeRate : nil,
            backtime: a.display == .studio && a.studioFace == .backtime
        )
    }

    private func sendFloat() {
        // 開いている途中（floatBusy）にも送る。途中で時刻が合ったとき、小窓が古い状態のまま開かないように
        guard ClockPip.shared.isActive || floatBusy else { return }
        ClockPip.shared.update(floatParams())
    }

    private func toggleFloat() {
        floatBusy = true
        hideSoon()
        Task {
            defer { floatBusy = false }
            do {
                _ = try await ClockPip.shared.toggle(floatParams())
            } catch {
                print("onsec: フロート表示を開けませんでした: \(error)")
                showNote(L("フロート表示を開始できません（\(error.localizedDescription)）", "Could not open the floating window (\(error.localizedDescription))"))
            }
        }
    }
}

/// 画面のいちばん速い描き替えの回数（1秒あたり）。ProMotion の iPhone は 120、それ以外は 60。
/// Info.plist の CADisableMinimumFrameDurationOnPhone で、iPhone でも 60 を超えて描ける
@MainActor
enum ScreenRate {
    static var max: Int { Swift.max(60, UIScreen.main.maximumFramesPerSecond) }
    /// 描いてから画面に出るまでの 1 コマぶん（ミリ秒）。秒の変わり目の絵は、このぶんだけ早く用意する
    static var leadMs: Double { 1000 / Double(max) }
}

/// 正しい秒の頭（と、数字が動いている 120 ミリ秒の間）に描き直す予定
struct ClockSchedule: TimelineSchedule {
    var shiftMs: Double
    var animating: Bool
    /// 動いている間に描く1秒あたりの回数（ScreenRate.max を作るときに入れる）
    var fps = 60

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var t = start.timeIntervalSince1970 * 1000
        var first = true
        let shift = shiftMs, anim = animating && mode == .normal
        return AnyIterator {
            if first {
                first = false
                return start
            }
            t = DigitAnim.nextDraw(afterDeviceMs: t, shiftMs: shift, animating: anim, fps: Double(fps))
            return Date(timeIntervalSince1970: t / 1000)
        }
    }
}

/// 同期の状態の印：○ 正常、▲ 注意、■ 未同期（色だけに頼らず形でも伝える）
struct StatusMark: View {
    let level: SyncStatus.Level
    let color: Color

    var body: some View {
        switch level {
        case .ok:
            Circle().stroke(color, lineWidth: 1.5).frame(width: 10, height: 10)
        case .warn:
            Triangle().fill(color).frame(width: 16, height: 14)
        case .stop:
            Rectangle().fill(color).frame(width: 13, height: 13)
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// 電池の絵と残量（Web の batteryIcon と同じ形。26×13）
struct BatteryBadge: View {
    let reading: BatteryReading
    let color: Color
    var showPercent = true

    var body: some View {
        HStack(spacing: 6) {
            Canvas { ctx, _ in
                ctx.stroke(Path(roundedRect: CGRect(x: 0.75, y: 0.75, width: 21.5, height: 11.5), cornerRadius: 3), with: .color(color.opacity(0.6)), lineWidth: 1.5)
                ctx.fill(Path(roundedRect: CGRect(x: 23.5, y: 4, width: 2, height: 5), cornerRadius: 1), with: .color(color.opacity(0.6)))
                ctx.fill(Path(roundedRect: CGRect(x: 2.5, y: 2.5, width: max(1.5, 18 * reading.level), height: 8), cornerRadius: 1.5), with: .color(color))
                if reading.charging {
                    var bolt = Path()
                    bolt.move(to: CGPoint(x: 12.6, y: 1.6))
                    bolt.addLine(to: CGPoint(x: 8.4, y: 7))
                    bolt.addLine(to: CGPoint(x: 11.4, y: 7))
                    bolt.addLine(to: CGPoint(x: 10.4, y: 11.4))
                    bolt.addLine(to: CGPoint(x: 14.6, y: 6))
                    bolt.addLine(to: CGPoint(x: 11.6, y: 6))
                    bolt.closeSubpath()
                    ctx.fill(bolt, with: .color(.black))
                    ctx.stroke(bolt, with: .color(color), lineWidth: 0.8)
                }
            }
            .frame(width: 26, height: 13)
            if showPercent { Text("\(reading.percent)%") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("バッテリー \(reading.percent)%\(reading.charging ? "、充電中" : "")", "Battery \(reading.percent)%\(reading.charging ? ", charging" : "")"))
    }
}

/// 時計をタップすると下に並ぶ操作。暗い現場でも手袋でも押せるよう、高さ 52 で絵と文字の組にする
struct ChromeButton: View {
    static let height: CGFloat = 52

    let title: String
    let symbol: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(width: 24)
                Text(title).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(UI.text)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity).frame(height: Self.height)
            .background(UI.key, in: RoundedRectangle(cornerRadius: 14))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 小さなボタン（枠 #3A3E42、地 #16181A、角 6）
struct ToolButton: View {
    let title: String
    var small = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).lineLimit(1).fixedSize()
            }
            .font(.system(size: small ? 13 : 14))
            .foregroundStyle(UI.text)
            .padding(.horizontal, small ? 10 : 14)
            .padding(.vertical, small ? 5 : 7)
            .background(UI.bg, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(UI.button, lineWidth: 1))
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// フロート表示の元になる層を画面に置く（層が画面の中にないと小窓を開けない）
struct PipHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        let layer = ClockPip.shared.displayLayer
        layer.frame = CGRect(x: 0, y: 0, width: 2, height: 2)
        v.layer.addSublayer(layer)
        ClockPip.shared.attach()
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// 折りたたみの折り目（半分だけ開いているときだけある）。iOS 27.1 から読める
struct Fold {
    let frame: CGRect
    /// 折り目が横に走っていて、面が上下に並ぶか（机に立てた形）
    var stacked: Bool { frame.width >= frame.height }

    static func read(_ proxy: GeometryProxy) -> Fold? {
        guard #available(iOS 27.1, *) else { return nil }
        guard let r = proxy.reservedRegions(kind: .division).first else { return nil }
        let f = r.frame
        // どちらの面も時計を置ける広さがあるときだけ分ける
        let size = proxy.size
        let ok = f.width >= f.height
            ? f.minY >= 120 && size.height - f.maxY >= 120
            : f.minX >= 160 && size.width - f.maxX >= 160
        return ok ? Fold(frame: f) : nil
    }
}
