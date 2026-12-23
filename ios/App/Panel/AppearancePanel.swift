import OnSecCore
import PhotosUI
import SwiftUI
import UIKit

/// 見た目の設定。時計の下の帯に、種類ごとの見出しで分けて出す（docs/design/v10/A.png）。
/// 選ぶとその場で上の時計が変わる。背の低い画面（横向きの iPhone）では見本を横に送る1段、それ以外では縦に送る。
struct AppearancePanel: View {
    let store: AppearanceStore
    let zones: ZoneStore
    @Bindable var tone: ToneEngine
    let short: Bool
    let insets: EdgeInsets
    let onLipSync: () -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab = PanelTab.looks
    @State private var message: String?
    /// 上書きしてよいかを聞いている保存枠
    @State private var overwriteSlot: Int?
    /// 保存されていない見た目から切り替えるとき、先に保存するかを聞く
    @State private var pending: Appearance?
    @State private var pickingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    /// 電池の残量を、タップしなくても出し続けるか（見た目のテンプレートとは別に、この端末に覚える）
    @AppStorage(BatterySetting.key) private var batteryAlways = false

    private var a: Appearance { store.appearance }

    var body: some View {
        VStack(spacing: 0) {
            tabs
            Group {
                switch tab {
                case .looks: looks
                case .saved: saved
                case .shape: shape
                case .font: FontList(store: store, short: short, insets: insets)
                case .color: rows { colorRows }
                case .background: rows { backgroundRow; imageDimRow; effectRows }
                case .tone: rows { toneRows }
                case .time: rows { timeRows }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(UI.text)
        .font(.system(size: 15))
        .background(UI.bg)
        .alert(
            L("メモリー\((overwriteSlot ?? 0) + 1)に上書きしますか？", "Overwrite Memory \((overwriteSlot ?? 0) + 1)?"),
            isPresented: Binding(get: { overwriteSlot != nil }, set: { if !$0 { overwriteSlot = nil } }),
            presenting: overwriteSlot
        ) { i in
            Button(L("上書き", "Overwrite"), role: .destructive) {
                store.saveSlot(i, a)
                message = L("メモリー\(i + 1)に上書きしました", "Overwrote Memory \(i + 1)")
            }
            Button(L("キャンセル", "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("登録済みの設定は失われます", "The look saved there will be replaced."))
        }
        .alert(
            L("現在の設定は未保存です", "The current look is not saved"),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { next in
            ForEach(0..<AppearanceStore.slotCount, id: \.self) { i in
                let used = store.slots[i] != nil
                Button(used ? L("メモリー\(i + 1)に上書きして切替", "Overwrite Memory \(i + 1) and switch") : L("メモリー\(i + 1)に保存して切替", "Save to Memory \(i + 1) and switch")) {
                    store.saveSlot(i, a)
                    store.set(next)
                }
            }
            Button(L("保存せず切替", "Switch without saving"), role: .destructive) { store.set(next) }
            Button(L("キャンセル", "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("切替前にメモリーへ保存しますか？", "Save it before switching?"))
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            photoItem = nil
            Task { await usePhoto(item) }
        }
        .onChange(of: tab) { message = nil }
        #if DEBUG
        .onAppear { if let t = PanelTab.allCases.first(where: { "\($0)" == DebugHarness.open }) { tab = t } }
        #endif
        .environment(\.colorScheme, .dark)
    }

    // MARK: 見出し

    private var tabs: some View {
        HStack(spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(PanelTab.allCases, id: \.self) { t in
                        let on = tab == t
                        Button { tab = t } label: {
                            Text(t.label)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(on ? UI.text : UI.sub)
                                .padding(.horizontal, 10)
                                .frame(height: 46)
                                .overlay(alignment: .bottom) {
                                    if on { Rectangle().fill(UI.text).frame(height: 2.5).padding(.horizontal, 10).padding(.bottom, 5) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .padding(.leading, -10)
            Button(action: onClose) {
                Text(L("完了", "Done")).font(.system(size: 16, weight: .semibold))
                    .padding(.horizontal, 10).frame(height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -10)
        }
        .padding(.leading, insets.leading).padding(.trailing, insets.trailing)
    }

    // MARK: 見本

    private var looks: some View {
        Strip(short: short, insets: insets, minWidth: 142, selected: Template.all.first { a.sameLook($0.value) }?.id) {
            ForEach(Template.all) { t in templateButton(t).id(t.id) }
        }
    }

    private var saved: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(0..<AppearanceStore.slotCount, id: \.self) { i in slotTile(i) }
                }
                HStack(spacing: 14) {
                    if let message { note(message) }
                    Spacer(minLength: 0)
                    Button(L("初期値に戻す", "Reset to default")) { switchTo(.default) }
                        .font(.system(size: 14)).underline().foregroundStyle(UI.sub).frame(minHeight: 32)
                }
            }
            .frame(maxWidth: 720)
            .padding(.top, 6)
            .padding(insets)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: 形

    private var shape: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 20) {
                    Picker(L("表示", "Display"), selection: Binding(get: { a.display }, set: { v in set { $0.display = v } })) {
                        Text(L("デジタル", "Digital")).tag(DisplayMode.digital)
                        Text(L("アナログ", "Analog")).tag(DisplayMode.analog)
                        Text(L("スタジオ", "Studio")).tag(DisplayMode.studio)
                    }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
                    if a.display == .analog {
                        Picker(L("秒針", "Second hand"), selection: Binding(get: { a.secondMotion }, set: { v in set { $0.secondMotion = v } })) {
                            Text(L("ステップ秒針", "Tick")).tag(SecondMotion.tick)
                            Text(L("スイープ秒針", "Sweep")).tag(SecondMotion.sweep)
                        }
                        .labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                }
                .padding(.leading, insets.leading).padding(.trailing, insets.trailing)
            }
            .scrollIndicators(.hidden)
            .frame(height: 40)
            switch a.display {
            case .analog:
                Strip(short: short, insets: insets, minWidth: 92, selected: a.analogFace) {
                    ForEach(AnalogFaceDef.all, id: \.id) { f in faceTile(f).id(f.id) }
                }
            case .studio:
                rows { studioRows }
            case .digital:
                rows { transitionRow }
            }
        }
    }

    @ViewBuilder
    private var studioRows: some View {
        row(L("レイアウト", "Style")) {
            Picker(L("レイアウト", "Style"), selection: Binding(get: { a.studioFace }, set: { v in set { $0.studioFace = v } })) {
                ForEach(StudioFace.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        if a.studioFace == .zones {
            zoneRow
            secondZoneRow
        } else if a.studioFace == .led {
            note(L("フォントは7セグ固定。数字のカラーが標準のときはLEDレッドで表示し、変更するとその色になります", "Uses the 7-segment font. Digits are LED red until you change the digit color"))
        } else if a.studioFace.showsTimecode {
            row(L("フレームレート", "Frame rate")) {
                Picker(L("フレームレート", "Frame rate"), selection: Binding(get: { a.timecodeRate }, set: { v in set { $0.timecodeRate = v } })) {
                    ForEach(TimecodeRate.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
            }
            note(a.timecodeRate.dropFrame
                ? L("SMPTEドロップフレーム。0時起点のタイムオブデイで、規格上、実時刻との差が最大 約0.15秒生じます", "SMPTE drop-frame time of day, counted from midnight. By design it can differ from real time by up to about 0.15 s")
                : L("SMPTEノンドロップフレーム。0時起点のタイムオブデイです", "SMPTE non-drop time of day, counted from midnight"))
        } else if a.studioFace.hasFraction {
            fractionRows
        }
    }

    @ViewBuilder
    private var fractionRows: some View {
        if a.studioFace == .ring {
            row(L("リング動作", "Ring motion")) {
                Picker(L("リング動作", "Ring motion"), selection: Binding(get: { a.ringMotion }, set: { v in set { $0.ringMotion = v } })) {
                    Text(L("積算", "Fill")).tag(SecondMotion.tick)
                    Text(L("スイープ", "Sweep")).tag(SecondMotion.sweep)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 0)
            }
        }
        row(L("秒以下", "Fraction")) {
            Picker(L("秒以下", "Fraction"), selection: Binding(get: { a.msDigits }, set: { v in set { $0.msDigits = v } })) {
                Text(L("1/1000", "ms")).tag(3)
                Text(L("1/100", "1/100 s")).tag(2)
                Text(L("OFF", "None")).tag(0)
            }
            .pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
        }
        note(L("表示は画面のリフレッシュレート（この端末は最大\(ScreenRate.max) Hz、1コマ\(String(format: "%.1f", ScreenRate.leadMs)) ms）で更新されます。同期誤差（通常 数〜十数 ms）未満の桁は参考値です。", "The screen redraws up to \(ScreenRate.max) times a second (\(String(format: "%.1f", ScreenRate.leadMs)) ms steps), so the last digit skips. Digits finer than the sync error (usually a few to a dozen ms) are approximate."))
    }

    @ViewBuilder
    private var transitionRow: some View {
        row(L("トランジション", "Digit transition")) {
            Picker(L("トランジション", "Digit transition"), selection: Binding(get: { a.transition }, set: { v in set { $0.transition = v } })) {
                ForEach(OnSecCore.Transition.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        if reduceMotion {
            note(L("「視差効果を減らす」がオンのため、トランジションは無効です", "Reduce Motion is on, so digits change instantly"))
        }
    }

    private func faceTile(_ f: AnalogFaceDef) -> some View {
        let on = f.id == a.analogFace
        return Button {
            set { $0.analogFace = f.id }
        } label: {
            VStack(spacing: 5) {
                Group {
                    if let dir = f.photo {
                        // 実物風は縮めた見本の1枚だけを出す
                        if let img = PhotoFaces.image(dir, "thumb") {
                            Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fit).clipShape(Circle())
                        }
                    } else {
                        AnalogClock(face: f, look: a, time: nil)
                    }
                }
                .padding(5)
                .frame(maxWidth: .infinity).frame(height: short ? 68 : 88)
                .background(Color(hex: a.backgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .tileFrame(on)
                TileName(text: f.label(), on: on)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("文字盤「\(f.label())」を適用", "Use dial \(f.label())"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: 色

    @ViewBuilder
    private var colorRows: some View {
        colorRow(L("数字", "Digits"), \.digit)
        colorRow(L("セパレーター（:）", "Separator (:)"), \.separator)
        colorRow(L("サブテキスト", "Secondary text"), \.sub)
        colorRow(L("警告", "Warning"), \.warn)
        colorRow(L("未同期", "Not synced"), \.stop)
        if let c = contrast, c.ratio < Contrast.minimum {
            let r = String(format: "%.1f", c.ratio), m = String(format: "%.1f", Contrast.minimum)
            WarnLine(text: c.byEffect
                ? L("エフェクトの高輝度部とのコントラスト不足（\(r):1、推奨 \(m):1 以上）", "Low contrast with the bright parts of the effect; hard to read from a distance (\(r) : 1; aim for \(m) : 1 or more)")
                : L("背景とのコントラスト不足（\(r):1、推奨 \(m):1 以上）", "Low contrast with the background; hard to read from a distance (\(r) : 1; aim for \(m) : 1 or more)"))
        }
        if a.display == .analog, AnalogFaceDef.find(a.analogFace).photo != nil {
            note(L("この文字盤は画像のため、カラー設定は適用されません", "The current dial is an image, so colors do not apply"))
        }
        if let message { note(message) }
    }

    // MARK: 時刻

    @ViewBuilder
    private var timeRows: some View {
        row(L("表示形式", "Time format")) {
            Picker(L("表示形式", "Time format"), selection: Binding(get: { a.hourFormat }, set: { v in set { $0.hourFormat = v } })) {
                ForEach(HourFormat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        zoneRow
        batteryRow
        // Apple の決まり（5.1.1）：プライバシーポリシーはアプリの中から開けること
        HStack(spacing: 18) {
            Link(L("プライバシーポリシー", "Privacy Policy"), destination: Self.page("privacy"))
            Link(L("サポート", "Support"), destination: Self.page("support"))
            Spacer(minLength: 0)
        }
        .font(.system(size: 14)).underline().foregroundStyle(UI.sub)
        .frame(minHeight: 48)
    }

    /// トーンの設定（docs/design/v10/studio.png）と、リップシンクの入り口
    @ViewBuilder
    private var toneRows: some View {
        row(L("トーン", "Tone")) {
            Picker(L("トーン", "Tone"), selection: $tone.mode) {
                Text(L("OFF", "Off")).tag(ToneMode.off)
                Text(L("毎秒", "Every second")).tag(ToneMode.everySecond)
                Text(L("毎分00秒", "Every minute")).tag(ToneMode.everyMinute)
                Text(L("時報", "Time signal")).tag(ToneMode.timeSignal)
            }
            // 4 つを横に並べると、iPhone の幅に収まらない
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        row(L("リップシンク", "Lip sync")) {
            ToolButton(title: L("スケールを表示", "Open scale"), action: onLipSync)
            Spacer(minLength: 0)
        }
        row(L("音源", "Sound")) {
            Picker(L("音源", "Sound"), selection: $tone.sound) {
                Text("1 kHz").tag(ToneSound.sine)
                Text(L("クリック", "Click")).tag(ToneSound.click)
                Text(L("ウッドブロック", "Wood")).tag(ToneSound.wood)
            }
            .pickerStyle(.segmented).fixedSize()
            .disabled(tone.mode == .timeSignal)
            Spacer(minLength: 0)
        }
        row(L("消音モード", "Silent mode")) {
            Picker(L("消音モード", "Silent mode"), selection: $tone.ignoresSilent) {
                Text(L("無視", "Ignore")).tag(true)
                Text(L("連動", "Follow")).tag(false)
            }
            .pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
        }
        if let e = tone.error {
            WarnLine(text: L("トーンを出力できません（\(e)）", "Cannot play the tone (\(e))"))
        }
        note(tone.mode == .timeSignal
            ? L("時報：57・58・59秒 予報音 440 Hz ／ 00秒 正報音 880 Hz", "Time signal: 440 Hz at 57, 58 and 59 s, 880 Hz at 00 s")
            : L("同期時刻の秒頭に出力。未同期時は停止します", "Plays on the synced second. Stops while not synced"))
    }

    /// 公開しているページ（日本語以外は英語のページ）
    static func page(_ name: String) -> URL {
        URL(string: "https://onsec.seventh-well.com\(Lang.ja ? "" : "/en")/\(name)/")!
    }

    // MARK: 部品

    /// 設定の行を並べる。幅があれば2列にする
    private func rows<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 32, alignment: .topLeading)], alignment: .leading, spacing: 0) { content() }
                .padding(insets)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 13)).foregroundStyle(UI.sub).padding(.vertical, 8)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(UI.sub).frame(width: 118, alignment: .leading)
            // 選ぶ部品の名前は読み上げ用。画面には左の見出しだけを出す
            content().labelsHidden()
        }
        .frame(minHeight: 48)
    }

    private func set(_ f: (inout Appearance) -> Void) {
        var v = a
        f(&v)
        store.set(v)
    }

    private var zoneRow: some View {
        let now = Date()
        return row(L("タイムゾーン", "Time zone")) {
            Picker(L("タイムゾーン", "Time zone"), selection: Binding(get: { zones.choice }, set: { zones.set($0) })) {
                Text(L("端末の設定（\(Zone.label(.current, at: now))）", "This device (\(Zone.label(.current, at: now)))")).tag(Zone.device)
                ForEach(Zone.fixed, id: \.self) { z in Text(Zone.label(TimeZone(identifier: z)!, at: now)).tag(z) }
                Section(L("その他の地域", "Other regions")) {
                    ForEach(Zone.others(), id: \.self) { z in Text(z.replacingOccurrences(of: "_", with: " ")).tag(z) }
                }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// デュアルゾーンの 2 つめの地域
    private var secondZoneRow: some View {
        let now = Date()
        return row(L("サブゾーン", "Second zone")) {
            Picker(L("サブゾーン", "Second zone"), selection: Binding(get: { zones.secondChoice }, set: { zones.setSecond($0) })) {
                ForEach(Zone.fixed, id: \.self) { z in Text(Zone.label(TimeZone(identifier: z)!, at: now)).tag(z) }
                Section(L("その他の地域", "Other regions")) {
                    ForEach(Zone.others(), id: \.self) { z in Text(z.replacingOccurrences(of: "_", with: " ")).tag(z) }
                }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var batteryRow: some View {
        row(L("バッテリー表示", "Battery")) {
            Picker(L("バッテリー表示", "Battery"), selection: $batteryAlways) {
                Text(L("タップ時のみ", "On tap")).tag(false)
                Text(L("常時", "Always")).tag(true)
            }
            .pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
        }
    }

    private func colorRow(_ label: String, _ key: WritableKeyPath<Appearance, String>) -> some View {
        row(label) {
            ColorPicker(label, selection: Binding(
                get: { Color(hex: a[keyPath: key]) },
                set: { c in set { $0[keyPath: key] = c.hexString } }
            ), supportsOpacity: false)
            .labelsHidden()
            HexField(value: a[keyPath: key], label: label) { v in
                if let v {
                    set { $0[keyPath: key] = v }
                } else {
                    message = L("#RRGGBB 形式で入力してください（例：#E8E6E1）", "Enter a color as #RRGGBB (e.g. #E8E6E1)")
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// 背景：色か画像（Web の panel.ts の backgroundRow）
    private var backgroundRow: some View {
        let isImage: Bool = { if case .image = a.background { return true } else { return false } }()
        return row(L("背景", "Background")) {
            Picker(L("背景", "Background"), selection: Binding(
                get: { isImage },
                set: { img in
                    if img { pickingPhoto = true } else { set { $0.background = .color($0.bgColor) } }
                }
            )) {
                Text(L("色", "Color")).tag(false)
                Text(L("画像", "Image")).tag(true)
            }
            .pickerStyle(.segmented).fixedSize()
            .accessibilityLabel(L("背景の種類", "Background type"))
            if isImage {
                ToolButton(title: L("画像を変更", "Change image"), small: true) { pickingPhoto = true }
            } else {
                ColorPicker("", selection: Binding(
                    get: { Color(hex: a.backgroundColor) },
                    set: { c in set { $0.background = .color(c.hexString); $0.bgColor = c.hexString } }
                ), supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel(L("背景色", "Background color"))
                // 形が正しくなければ元の値に戻す（Web と同じく知らせは出さない）
                HexField(value: a.backgroundColor, label: L("背景色", "Background color")) { v in
                    if let v { set { $0.background = .color(v); $0.bgColor = v } }
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var imageDimRow: some View {
        if case let .image(_, dim) = a.background {
            SliderRow(label: L("ディマー", "Image dimming"), value: dim * 100, range: 0...80, step: 5, unit: "%") { v in
                set { if case let .image(id, _) = $0.background { $0.background = .image(id: id, dim: v / 100) } }
            }
        }
        if let message { note(message) }
    }

    /// 選んだ写真をアプリの中に保存して背景にする（20MB まで。Web と同じ）
    private func usePhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                message = L("画像を読み込めません", "Could not load the image")
                return
            }
            if data.count > FileStore.maxBytes {
                message = L("画像サイズの上限（20 MB）を超えています", "Image is too large (20 MB max)")
                return
            }
            guard UIImage(data: data) != nil else {
                message = L("画像を読み込めません", "Could not load the image")
                return
            }
            let id = FileStore.newId("img")
            try FileStore.put(data: data, id: id, ext: "img")
            set { $0.background = .image(id: id, dim: 0.35) }
        } catch {
            message = L("画像を読み込めません（\(error.localizedDescription)）", "Could not load the image (\(error.localizedDescription))")
        }
    }

    /// 背景エフェクト（Web の panel.ts の effectRows）
    @ViewBuilder
    private var effectRows: some View {
        let e = a.effect
        row(L("背景エフェクト", "Background effect")) {
            Picker(L("背景エフェクト", "Background effect"), selection: Binding(get: { e.id }, set: { v in setEffect { $0.id = v } })) {
                Text(L("OFF", "None")).tag("none")
                ForEach(EffectGroup.allCases, id: \.self) { g in
                    Section(g.label()) {
                        ForEach(EffectDef.all.filter { $0.group == g }, id: \.id) { d in Text(d.name()).tag(d.id) }
                    }
                }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
            .disabled(!EffectSupport.available)
        }
        if !EffectSupport.available {
            note(L("この端末は背景エフェクトに非対応です", "Background effects are not available on this device"))
        } else if let def = EffectDef.find(e.id) {
            if reduceMotion {
                note(L("「視差効果を減らす」がオンのため、背景は静止画です", "Reduce Motion is on, so the background is shown as a still picture"))
            }
            SliderRow(label: L("強度", "Strength"), value: (e.strength * 100).rounded(), range: 0...100, step: 5, unit: "%") { v in
                setEffect { $0.strength = v / 100 }
            }
            SliderRow(label: L("速度", "Speed"), value: (e.speed * 100).rounded(), range: 25...200, step: 25, unit: "%") { v in
                setEffect { $0.speed = v / 100 }
            }
            row(L("エフェクトカラー", "Effect color")) {
                Picker(L("エフェクトカラー", "Effect color"), selection: Binding(
                    get: { e.color == nil },
                    set: { same in setEffect { $0.color = same ? nil : a.effectColor } }
                )) {
                    Text(L("数字に連動", "Same as digits")).tag(true)
                    Text(L("カスタム", "Custom")).tag(false)
                }
                .pickerStyle(.segmented).fixedSize()
                .accessibilityLabel(L("エフェクトカラー", "Effect color"))
                if e.color != nil {
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: a.effectColor) },
                        set: { c in setEffect { $0.color = c.hexString } }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel(L("エフェクトカラーを選択", "Pick effect color"))
                }
                Spacer(minLength: 0)
            }
            if def.points {
                row(L("パーティクル数", "Particles")) {
                    Picker(L("パーティクル数", "Particles"), selection: Binding(get: { e.particles }, set: { n in setEffect { $0.particles = n } })) {
                        ForEach(EffectCatalog.particleCounts, id: \.self) { n in
                            Text(Lang.ja ? (n >= 10000 ? "\(n / 10000)万" : "\(n / 1000)千") : "\(n / 1000)k").tag(n)
                        }
                    }
                    .pickerStyle(.segmented).fixedSize()
                    .accessibilityLabel(L("パーティクル数", "Particles"))
                    Spacer(minLength: 0)
                }
            }
            if def.usesSecond {
                checkRow(L("秒に同期", "Move on the exact second"), e.syncToSecond) { v in setEffect { $0.syncToSecond = v } }
            }
            checkRow(L("省電力（30 fps）", "Power saving (30 fps max)"), e.lowPower) { v in setEffect { $0.lowPower = v } }
        }
    }

    private func setEffect(_ f: (inout EffectSettings) -> Void) {
        set { f(&$0.effect) }
    }

    private func checkRow(_ label: String, _ value: Bool, _ commit: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { value }, set: commit))
            .tint(UI.sub)
            .frame(minHeight: 48)
    }

    /// 数字と背景の見分けやすさ。背景が画像なら平均の明るさ。エフェクトがあれば、いちばん明るく光った所とも比べて低いほう
    private var contrast: (ratio: Double, byEffect: Bool)? {
        let fg = Contrast.luminance(Contrast.rgb(a.digit))
        let bg: (Double, Double, Double)
        switch a.background {
        case .color(let c):
            bg = Contrast.rgb(c)
        case let .image(id, dim):
            guard let avg = BackgroundImages.averageRGB(id) else { return nil }
            bg = (avg.0 * (1 - dim), avg.1 * (1 - dim), avg.2 * (1 - dim))
        }
        let base = Contrast.ratio(fg, Contrast.luminance(bg))
        if a.effect.id == "none" || !EffectSupport.available { return (base, false) }
        let peak = Contrast.ratio(fg, Contrast.luminance(Contrast.effectPeak(bg: bg, fx: Contrast.rgb(a.effectColor), strength: a.effect.strength)))
        return peak < base ? (peak, true) : (base, false)
    }

    private func templateButton(_ t: Template) -> some View {
        let v = t.value
        let on = a.sameLook(v)
        return Button {
            switchTo(a.applying(template: v))
        } label: {
            VStack(spacing: 6) {
                // 実際の時刻の形で見せる（区切りの色と幅も分かるように）
                sample(v)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity).frame(height: short ? 82 : 78)
                    .background(Color(hex: v.bgColor), in: RoundedRectangle(cornerRadius: 12))
                    .tileFrame(on)
                TileName(text: t.label, on: on)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("プリセット「\(t.label)」を適用", "Use template \(t.label)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func sample(_ v: Appearance) -> some View {
        let f = Font(FontRegistry.shared.font(v.font, weight: v.weight, size: 40))
        let c = Font(FontRegistry.shared.font(v.font, weight: 400, size: 40))
        return HStack(spacing: 2) {
            ForEach(Array(["19", ":", "46", ":", "07"].enumerated()), id: \.offset) { _, t in
                Text(t).font(t == ":" ? c : f).foregroundStyle(Color(hex: t == ":" ? v.separator : v.digit))
            }
        }
        .fixedSize()
        .fitted()
    }

    private func slotTile(_ i: Int) -> some View {
        let label = L("メモリー\(i + 1)", "Memory \(i + 1)")
        return VStack(spacing: 4) {
            if let saved = store.slots[i] {
                SlotPreview(look: saved) { switchTo(saved) }
                    .accessibilityLabel(L("\(label)を呼び出す", "Use \(label)"))
                Text(label).font(.system(size: 13)).foregroundStyle(UI.sub)
                // 間違って押しても消えないように、上書きの前に確かめる
                Button(L("上書き", "Overwrite")) { overwriteSlot = i }
                .font(.system(size: 14)).underline().foregroundStyle(UI.sub).frame(minWidth: 44, minHeight: 32)
            } else {
                Button {
                    store.saveSlot(i, a)
                    message = L("メモリー\(i + 1)に保存しました", "Saved to Memory \(i + 1)")
                } label: {
                    Text(L("＋ 保存", "+ Save here"))
                        .font(.system(size: 12)).foregroundStyle(UI.sub)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(UI.button, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text(label).font(.system(size: 13)).foregroundStyle(UI.sub)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 切り替える。今の見た目がどこにも保存されていなければ、先に保存するかを聞く
    private func switchTo(_ next: Appearance) {
        if store.isKept(a) || a == next {
            store.set(next)
            message = nil
        } else {
            pending = next
        }
    }
}

/// 設定の見出し
enum PanelTab: CaseIterable {
    case looks, saved, shape, font, color, background, tone, time

    var label: String {
        switch self {
        case .looks: L("プリセット", "Presets")
        case .saved: L("メモリー", "Memory")
        case .shape: L("フェイス", "Face")
        case .font: L("フォント", "Font")
        case .color: L("カラー", "Color")
        case .background: L("背景", "Background")
        case .tone: L("トーン", "Tone")
        case .time: L("時刻", "Time")
        }
    }
}

/// 見本の並び。背の低い画面では横に送る1段、それ以外では縦に送る。開いたとき、いま選んでいるものが見えるようにする
struct Strip<ID: Hashable, C: View>: View {
    let short: Bool
    let insets: EdgeInsets
    let minWidth: CGFloat
    let selected: ID?
    @ViewBuilder let content: C

    var body: some View {
        ScrollViewReader { reader in
            Group {
                if short {
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            Group { content }.frame(width: minWidth)
                        }
                        .padding(.vertical, 6)
                        .padding(.leading, insets.leading).padding(.trailing, insets.trailing)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), spacing: 14)], spacing: 14) { content }
                            .padding(.top, 8)
                            .padding(insets)
                    }
                }
            }
            .onAppear { if let selected { reader.scrollTo(selected, anchor: .center) } }
        }
    }
}

/// 見本の下に出す名前
struct TileName: View {
    let text: String
    let on: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? UI.text : UI.sub)
            .lineLimit(1).minimumScaleFactor(0.8)
    }
}

extension View {
    /// 見本の枠。選んでいるものは、すきまをあけた太い枠で囲む
    func tileFrame(_ on: Bool) -> some View {
        overlay(RoundedRectangle(cornerRadius: 12).stroke(UI.line, lineWidth: 1))
            .overlay { if on { RoundedRectangle(cornerRadius: 15).stroke(UI.text, lineWidth: 2.5).padding(-4) } }
    }

    /// 枠より大きいときだけ、縦横の比を保って縮める
    func fitted() -> some View { FitLayout { self } }
}

/// 中身をもとの大きさで測り、枠に入らないときだけ縮めて真ん中に置く
private struct FitLayout<C: View>: View {
    @ViewBuilder let content: C
    @State private var natural = CGSize(width: 1, height: 1)

    var body: some View {
        GeometryReader { g in
            content
                .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
                .scaleEffect(min(1, g.size.width / max(1, natural.width), g.size.height / max(1, natural.height)))
                .frame(width: g.size.width, height: g.size.height)
        }
    }
}

/// 保存枠の見本（「12:00」をその見た目で）
struct SlotFace: View {
    let look: Appearance

    var body: some View {
        Text("12:00")
            .font(Font(FontRegistry.shared.font(look.font, weight: look.weight, size: 20)).monospacedDigit())
            .foregroundStyle(Color(hex: look.digit))
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(Color(hex: look.backgroundColor), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(UI.button, lineWidth: 1))
    }
}

struct SlotPreview: View {
    let look: Appearance
    let action: () -> Void

    var body: some View {
        Button(action: action) { SlotFace(look: look) }.buttonStyle(.plain)
    }
}

/// 色の 16 進の欄。確定したときに形を確かめ、正しくなければ元に戻して知らせる（nil を渡す）
struct HexField: View {
    let value: String
    let label: String
    let commit: (String?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text)
            .font(.system(size: 13, design: .monospaced))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .focused($focused)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(width: 92)
            .background(UI.field, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(UI.button))
            .accessibilityLabel(L("\(label)（16進）", "\(label) (hex)"))
            .onAppear { text = value.uppercased() }
            .onChange(of: value) { if !focused { text = value.uppercased() } }
            .onSubmit(apply)
            .onChange(of: focused) { if !focused { apply() } }
    }

    private func apply() {
        let t = text.trimmingCharacters(in: .whitespaces)
        let v = (t.hasPrefix("#") ? t : "#" + t).uppercased()
        if v == value.uppercased() { return }
        if Appearance.isHex(v) {
            commit(v)
        } else {
            text = value.uppercased()
            commit(nil)
        }
    }
}

/// 太さ（100〜900、100 ずつ）。指を離したときに決める
struct WeightRow: View {
    let weight: Int
    let commit: (Int) -> Void
    @State private var value: Double = 600
    @State private var dragging = false

    var body: some View {
        HStack(spacing: 10) {
            Text(L("ウェイト", "Weight")).foregroundStyle(UI.sub).frame(width: 118, alignment: .leading)
            Slider(value: $value, in: 100...900, step: 100) { editing in
                dragging = editing
                if !editing { commit(Int(value)) }
            }
            // 指で動かさない変え方（VoiceOver やキーボード）では「離した」が来ないので、変わった所で決める
            .onChange(of: value) { if !dragging, Int(value) != weight { commit(Int(value)) } }
            .tint(UI.text)
            .accessibilityLabel(L("ウェイト", "Weight"))
            Text("\(Int(value))").font(.system(size: 13).monospacedDigit()).frame(width: 40, alignment: .trailing)
        }
        .frame(minHeight: 48)
        .onAppear { value = Double(weight) }
        .onChange(of: weight) { value = Double(weight) }
    }
}

/// つまみで値を選ぶ行。離したときに決める（Web の rangeRow）
struct SliderRow: View {
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    let commit: (Double) -> Void
    @State private var v: Double = 0
    @State private var dragging = false

    var body: some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(UI.sub).frame(width: 118, alignment: .leading)
            Slider(value: $v, in: range, step: step) { editing in
                dragging = editing
                if !editing { commit(v) }
            }
            // 指で動かさない変え方（VoiceOver やキーボード）では「離した」が来ないので、変わった所で決める
            .onChange(of: v) { if !dragging, v != value { commit(v) } }
            .tint(UI.text)
            .accessibilityLabel(label)
            Text("\(Int(v))\(unit)").font(.system(size: 13).monospacedDigit()).frame(width: 48, alignment: .trailing)
        }
        .frame(minHeight: 48)
        .onAppear { v = value }
        .onChange(of: value) { v = value }
    }
}

/// 注意の1行（▲ と文）
struct WarnLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Triangle().fill(UI.warn).frame(width: 12, height: 10).padding(.top, 3)
            Text(text).font(.system(size: 12)).foregroundStyle(UI.warn).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
    }
}
