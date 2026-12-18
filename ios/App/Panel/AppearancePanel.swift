import OnSecCore
import PhotosUI
import SwiftUI
import UIKit

/// 見た目の設定（Web の web/src/appearance/panel.ts と同じ並び）。
/// 横長の画面では右に幅 380、縦長の画面では下に 62% の高さで出す。
struct AppearancePanel: View {
    static let sideWidth: CGFloat = 380

    let store: AppearanceStore
    let zones: ZoneStore
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message: String?
    /// 上書きしてよいかを聞いている保存枠
    @State private var overwriteSlot: Int?
    @State private var showFonts = false
    /// 保存されていない見た目から切り替えるとき、先に保存するかを聞く
    @State private var pending: Appearance?
    @State private var pickingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    /// 電池の残量を、タップしなくても出し続けるか（見た目のテンプレートとは別に、この端末に覚える）
    @AppStorage(BatterySetting.key) private var batteryAlways = false

    private var a: Appearance { store.appearance }

    var body: some View {
        VStack(spacing: 0) {
            if showFonts {
                FontList(store: store, onBack: { showFonts = false })
            } else {
                HStack {
                    Text(L("見た目の設定", "Appearance")).font(.system(size: 16, weight: .semibold))
                    Spacer()
                    // 見た目はそのままで、押せる範囲だけ広げる
                    Button(action: onClose) {
                        Text(L("閉じる", "Close"))
                            .font(.system(size: 14))
                            .foregroundStyle(UI.sub)
                            .padding(.horizontal, 12).padding(.vertical, 14)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, -12).padding(.vertical, -14)
                }
                .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { main }
                        .padding(.horizontal, 22).padding(.top, 4).padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .foregroundStyle(UI.text)
        .font(.system(size: 14))
        .background(UI.bg)
        .alert(
            L("保存\((overwriteSlot ?? 0) + 1)を上書きしますか？", "Overwrite slot \((overwriteSlot ?? 0) + 1)?"),
            isPresented: Binding(get: { overwriteSlot != nil }, set: { if !$0 { overwriteSlot = nil } }),
            presenting: overwriteSlot
        ) { i in
            Button(L("上書きする", "Overwrite"), role: .destructive) {
                store.saveSlot(i, a)
                message = L("保存\(i + 1)に上書きしました", "Overwrote slot \(i + 1)")
            }
            Button(L("やめる", "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("いま保存してある見た目は消えます", "The look saved there will be replaced."))
        }
        .overlay(alignment: .leading) { Rectangle().fill(UI.line).frame(width: 1) }
        .overlay {
            if let next = pending { confirm(next) }
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var main: some View {
        section(L("テンプレート", "Templates"))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Template.all) { t in templateButton(t) }
        }

        section(L("自分の設定", "My looks"))
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<AppearanceStore.slotCount, id: \.self) { i in slotTile(i) }
        }
        .padding(.top, 6).padding(.bottom, 10)
        if let message { note(message) }

        displayRows

        row(L("時刻の表し方", "Time format")) {
            Picker(L("時刻の表し方", "Time format"), selection: Binding(get: { a.hourFormat }, set: { v in set { $0.hourFormat = v } })) {
                ForEach(HourFormat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        zoneRow
        batteryRow

        colorRow(L("数字の色", "Digits"), \.digit)
        if let c = contrast, c.ratio < Contrast.minimum {
            let r = String(format: "%.1f", c.ratio), m = String(format: "%.1f", Contrast.minimum)
            WarnLine(text: c.byEffect
                ? L("背景エフェクトの明るい所との差が小さく、離れると読みにくい（\(r) : 1。\(m) : 1 以上がめやす）",
                    "Low contrast with the bright parts of the effect; hard to read from a distance (\(r) : 1; aim for \(m) : 1 or more)")
                : L("背景との差が小さく、離れると読みにくい（\(r) : 1。\(m) : 1 以上がめやす）",
                    "Low contrast with the background; hard to read from a distance (\(r) : 1; aim for \(m) : 1 or more)"))
        }
        colorRow(L("区切り（:）の色", "Separator (:)"), \.separator)
        colorRow(L("補足の文字の色", "Secondary text"), \.sub)
        backgroundRow
        if case let .image(_, dim) = a.background {
            SliderRow(label: L("画像の暗さ", "Image dimming"), value: dim * 100, range: 0...80, step: 5, unit: "%") { v in
                set { if case let .image(id, _) = $0.background { $0.background = .image(id: id, dim: v / 100) } }
            }
        }
        effectRows
        row(L("書体", "Font")) {
            Text(a.font.label).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
            ToolButton(title: L("一覧から選ぶ", "Choose"), small: true) { showFonts = true }
        }
        weightRow
        // 数字の切り替わりは、デジタルのときだけ効く
        if a.display == .digital {
            row(L("数字の切り替わり", "Digit transition")) {
                Picker(L("数字の切り替わり", "Digit transition"), selection: Binding(get: { a.transition }, set: { v in set { $0.transition = v } })) {
                    ForEach(OnSecCore.Transition.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
            }
            if reduceMotion {
                note(L("端末の設定で動きを減らしているため、数字は瞬時に切り替えています", "Reduce Motion is on, so digits change instantly")).padding(.leading, 124)
            }
        }
        colorRow(L("注意の色", "Warning"), \.warn)
        colorRow(L("未同期の色", "Not synced"), \.stop)
        HStack {
            Button(L("初期値に戻す", "Reset to default")) { switchTo(.default) }
                .font(.system(size: 13)).underline().foregroundStyle(UI.sub)
            Spacer()
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(UI.line).frame(height: 1) }
        // Apple の決まり（5.1.1）：プライバシーポリシーはアプリの中から開けること
        HStack(spacing: 18) {
            Link(L("プライバシーポリシー", "Privacy Policy"), destination: Self.page("privacy"))
            Link(L("サポート", "Support"), destination: Self.page("support"))
        }
        .font(.system(size: 12)).underline().foregroundStyle(UI.sub)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(UI.line).frame(height: 1) }
        .padding(.top, 22)
    }

    /// 表示の形（デジタル／アナログ）、アナログの文字盤と秒針（Web の panel.ts の displayRows）
    @ViewBuilder
    private var displayRows: some View {
        row(L("表示", "Display")) {
            Picker(L("表示", "Display"), selection: Binding(get: { a.display }, set: { v in set { $0.display = v } })) {
                Text(L("デジタル", "Digital")).tag(DisplayMode.digital)
                Text(L("アナログ", "Analog")).tag(DisplayMode.analog)
                Text(L("スタジオ", "Studio")).tag(DisplayMode.studio)
            }
            .pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
        }
        if a.display == .analog {
            section(L("文字盤", "Dials"))
            faceGrid(AnalogFaceDef.all.filter { $0.photo == nil })
            section(L("実物風", "Realistic"))
            note(L("画像で描いた文字盤です。色の設定は効きません（背景とエフェクトは効きます）。", "These dials are images. Color settings do not apply (background and effects do)."))
            faceGrid(AnalogFaceDef.all.filter { $0.photo != nil })
            row(L("秒針の動き", "Second hand")) {
                Picker(L("秒針の動き", "Second hand"), selection: Binding(get: { a.secondMotion }, set: { v in set { $0.secondMotion = v } })) {
                    Text(L("1秒ごと", "Tick")).tag(SecondMotion.tick)
                    Text(L("なめらか", "Sweep")).tag(SecondMotion.sweep)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
        if a.display == .studio {
            row(L("見た目", "Style")) {
                Picker(L("見た目", "Style"), selection: Binding(get: { a.studioFace }, set: { v in set { $0.studioFace = v } })) {
                    Text(L("輪", "Ring")).tag(StudioFace.ring)
                    Text(L("バー", "Bar")).tag(StudioFace.bar)
                    Text(L("タイムコード", "Timecode")).tag(StudioFace.timecode)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 0)
            }
            row(L("秒の下の桁", "Fraction")) {
                Picker(L("秒の下の桁", "Fraction"), selection: Binding(get: { a.msDigits }, set: { v in set { $0.msDigits = v } })) {
                    Text(L("ミリ秒", "ms")).tag(3)
                    Text(L("1/100秒", "1/100 s")).tag(2)
                    Text(L("なし", "None")).tag(0)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 0)
            }
            note(L("画面は1秒に60〜120回描き替わるため、いちばん下の桁は飛び飛びに進みます。時刻の誤差（ふだん数ミリ秒〜十数ミリ秒）より細かい桁は目安です。",
                   "The screen redraws 60 to 120 times a second, so the last digit skips. Digits finer than the sync error (usually a few to a dozen ms) are approximate."))
        }
    }

    private func faceGrid(_ faces: [AnalogFaceDef]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(faces, id: \.id) { f in faceTile(f) }
        }
    }

    private func faceTile(_ f: AnalogFaceDef) -> some View {
        let on = f.id == a.analogFace
        return Button {
            set { $0.analogFace = f.id }
        } label: {
            ZStack(alignment: .bottom) {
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
                .padding(.top, 6).padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(f.label())
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(hex: "#E8E6E1"))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
                    .padding(4)
            }
            .frame(height: 96)
            .background(Color(hex: a.backgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(UI.line, lineWidth: 1))
            .overlay { if on { RoundedRectangle(cornerRadius: 9).stroke(UI.text, lineWidth: 2).padding(-2) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("文字盤「\(f.label())」にする", "Use dial \(f.label())"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 公開しているページ（日本語以外は英語のページ）
    static func page(_ name: String) -> URL {
        URL(string: "https://onsec.kajisho5.workers.dev\(Lang.ja ? "" : "/en")/\(name)/")!
    }

    // MARK: 部品

    private func section(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(UI.sub).padding(.top, 12).padding(.bottom, 8)
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(UI.sub).padding(.top, 2).padding(.bottom, 8)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(UI.sub).frame(width: 114, alignment: .leading)
            // 選ぶ部品の名前は読み上げ用。画面には左の見出しだけを出す
            content().labelsHidden()
        }
        .frame(minHeight: 48)
        .overlay(alignment: .top) { Rectangle().fill(UI.line).frame(height: 1) }
    }

    private func set(_ f: (inout Appearance) -> Void) {
        var v = a
        f(&v)
        store.set(v)
    }

    private var zoneRow: some View {
        let now = Date()
        return row(L("時刻の地域", "Time zone")) {
            Picker(L("時刻の地域", "Time zone"), selection: Binding(get: { zones.choice }, set: { zones.set($0) })) {
                Text(L("この端末の地域（\(Zone.label(.current, at: now))）", "This device (\(Zone.label(.current, at: now)))")).tag(Zone.device)
                ForEach(Zone.fixed, id: \.self) { z in Text(Zone.label(TimeZone(identifier: z)!, at: now)).tag(z) }
                Section(L("ほかの地域", "Other regions")) {
                    ForEach(Zone.others(), id: \.self) { z in Text(z.replacingOccurrences(of: "_", with: " ")).tag(z) }
                }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var batteryRow: some View {
        row(L("電池の残量", "Battery")) {
            Picker(L("電池の残量", "Battery"), selection: $batteryAlways) {
                Text(L("タップしたとき", "On tap")).tag(false)
                Text(L("常に出す", "Always")).tag(true)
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
                    message = L("色は #RRGGBB の形（例：#E8E6E1）で入れてください", "Enter a color as #RRGGBB (e.g. #E8E6E1)")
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
                ToolButton(title: L("別の画像", "Change image"), small: true) { pickingPhoto = true }
            } else {
                ColorPicker("", selection: Binding(
                    get: { Color(hex: a.backgroundColor) },
                    set: { c in set { $0.background = .color(c.hexString); $0.bgColor = c.hexString } }
                ), supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel(L("背景の色", "Background color"))
                // 形が正しくなければ元の値に戻す（Web と同じく知らせは出さない）
                HexField(value: a.backgroundColor, label: L("背景の色", "Background color")) { v in
                    if let v { set { $0.background = .color(v); $0.bgColor = v } }
                }
            }
            Spacer(minLength: 0)
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            photoItem = nil
            Task { await usePhoto(item) }
        }
    }

    /// 選んだ写真をアプリの中に保存して背景にする（20MB まで。Web と同じ）
    private func usePhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                message = L("画像を読み込めませんでした", "Could not load the image")
                return
            }
            if data.count > FileStore.maxBytes {
                message = L("画像が大きすぎます（20MBまで）", "Image is too large (20 MB max)")
                return
            }
            guard UIImage(data: data) != nil else {
                message = L("画像を読み込めませんでした", "Could not load the image")
                return
            }
            let id = FileStore.newId("img")
            try FileStore.put(data: data, id: id, ext: "img")
            set { $0.background = .image(id: id, dim: 0.35) }
        } catch {
            message = L("画像を読み込めませんでした（\(error.localizedDescription)）", "Could not load the image (\(error.localizedDescription))")
        }
    }

    /// 背景エフェクト（Web の panel.ts の effectRows）
    @ViewBuilder
    private var effectRows: some View {
        let e = a.effect
        row(L("背景エフェクト", "Background effect")) {
            Picker(L("背景エフェクト", "Background effect"), selection: Binding(get: { e.id }, set: { v in setEffect { $0.id = v } })) {
                Text(L("なし", "None")).tag("none")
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
            note(L("この端末では背景エフェクトを使えません", "Background effects are not available on this device")).padding(.leading, 124)
        } else if let def = EffectDef.find(e.id) {
            if reduceMotion {
                note(L("端末の設定で動きを減らしているため、背景は止まった絵で出しています", "Reduce Motion is on, so the background is shown as a still picture")).padding(.leading, 124)
            }
            SliderRow(label: L("強さ", "Strength"), value: (e.strength * 100).rounded(), range: 0...100, step: 5, unit: "%") { v in
                setEffect { $0.strength = v / 100 }
            }
            SliderRow(label: L("速さ", "Speed"), value: (e.speed * 100).rounded(), range: 25...200, step: 25, unit: "%") { v in
                setEffect { $0.speed = v / 100 }
            }
            row(L("エフェクトの色", "Effect color")) {
                Picker(L("エフェクトの色", "Effect color"), selection: Binding(
                    get: { e.color == nil },
                    set: { same in setEffect { $0.color = same ? nil : a.effectColor } }
                )) {
                    Text(L("数字と同じ", "Same as digits")).tag(true)
                    Text(L("指定", "Custom")).tag(false)
                }
                .pickerStyle(.segmented).fixedSize()
                .accessibilityLabel(L("エフェクトの色", "Effect color"))
                if e.color != nil {
                    ColorPicker("", selection: Binding(
                        get: { Color(hex: a.effectColor) },
                        set: { c in setEffect { $0.color = c.hexString } }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel(L("エフェクトの色を選ぶ", "Pick effect color"))
                }
                Spacer(minLength: 0)
            }
            if def.points {
                row(L("粒子の数", "Particles")) {
                    Picker(L("粒子の数", "Particles"), selection: Binding(get: { e.particles }, set: { n in setEffect { $0.particles = n } })) {
                        ForEach(EffectCatalog.particleCounts, id: \.self) { n in
                            Text(Lang.ja ? (n >= 10000 ? "\(n / 10000)万" : "\(n / 1000)千") : "\(n / 1000)k").tag(n)
                        }
                    }
                    .pickerStyle(.segmented).fixedSize()
                    .accessibilityLabel(L("粒子の数", "Particles"))
                    Spacer(minLength: 0)
                }
            }
            if def.usesSecond {
                checkRow(L("正しい秒に合わせて動かす", "Move on the exact second"), e.syncToSecond) { v in setEffect { $0.syncToSecond = v } }
            }
            checkRow(L("省電力（1秒に30コマまで）", "Power saving (30 fps max)"), e.lowPower) { v in setEffect { $0.lowPower = v } }
        }
    }

    private func setEffect(_ f: (inout EffectSettings) -> Void) {
        set { f(&$0.effect) }
    }

    private func checkRow(_ label: String, _ value: Bool, _ commit: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { value }, set: commit))
            .tint(UI.text)
            .padding(.leading, 124)
            .frame(minHeight: 40)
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

    private var weightRow: some View {
        WeightRow(weight: a.weight) { w in set { $0.weight = w } }
            .overlay(alignment: .top) { Rectangle().fill(UI.line).frame(height: 1) }
    }

    private func templateButton(_ t: Template) -> some View {
        let v = t.value
        let on = a.sameLook(v)
        return Button {
            switchTo(a.applying(template: v))
        } label: {
            ZStack(alignment: .bottom) {
                Text("29")
                    .font(Font(FontRegistry.shared.font(v.font, weight: v.weight, size: 28)))
                    .foregroundStyle(Color(hex: v.digit))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, 18)
                Text(t.label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(hex: "#E8E6E1"))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 3))
                    .padding(4)
            }
            .frame(height: 72)
            .background(Color(hex: v.bgColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(UI.line, lineWidth: 1))
            .overlay { if on { RoundedRectangle(cornerRadius: 9).stroke(UI.text, lineWidth: 2).padding(-2) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("テンプレート「\(t.label)」にする", "Use template \(t.label)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func slotTile(_ i: Int) -> some View {
        let label = L("保存\(i + 1)", "Slot \(i + 1)")
        return VStack(spacing: 4) {
            if let saved = store.slots[i] {
                SlotPreview(look: saved) { switchTo(saved) }
                    .accessibilityLabel(L("\(label)の見た目にする", "Use \(label)"))
                Text(label).font(.system(size: 11)).foregroundStyle(UI.sub)
                // 間違って押しても消えないように、上書きの前に確かめる
                Button(L("上書き", "Overwrite")) { overwriteSlot = i }
                .font(.system(size: 12)).underline().foregroundStyle(UI.sub)
            } else {
                Button {
                    store.saveSlot(i, a)
                    message = L("保存\(i + 1)に保存しました", "Saved to slot \(i + 1)")
                } label: {
                    Text(L("＋ここに保存", "+ Save here"))
                        .font(.system(size: 12)).foregroundStyle(UI.sub)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(UI.button, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text(label).font(.system(size: 11)).foregroundStyle(UI.sub)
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

    private func confirm(_ next: Appearance) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { pending = nil }
            VStack(alignment: .leading, spacing: 4) {
                Text(L("今の見た目は保存されていません", "The current look is not saved")).font(.system(size: 15, weight: .semibold))
                Text(L("切り替える前に保存しますか？ 保存先を選んでください", "Save it before switching? Choose a slot."))
                    .font(.system(size: 12)).foregroundStyle(UI.sub)
                HStack(alignment: .top, spacing: 8) {
                    ForEach(0..<AppearanceStore.slotCount, id: \.self) { i in
                        let label = L("保存\(i + 1)", "Slot \(i + 1)")
                        let saved = store.slots[i]
                        VStack(spacing: 4) {
                            Button {
                                store.saveSlot(i, a)
                                store.set(next)
                                pending = nil
                                message = saved != nil
                                    ? L("前の見た目を\(label)に上書きしました", "Overwrote \(label) with the previous look")
                                    : L("前の見た目を\(label)に保存しました", "Saved the previous look to \(label)")
                            } label: {
                                Group {
                                    if let saved {
                                        SlotFace(look: saved)
                                    } else {
                                        Text(L("空き", "Empty")).font(.system(size: 12)).foregroundStyle(UI.sub)
                                            .frame(maxWidth: .infinity).frame(height: 44)
                                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(UI.button, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(saved != nil ? L("\(label)に上書きして切り替える", "Overwrite \(label) and switch") : L("\(label)に保存して切り替える", "Save to \(label) and switch"))
                            Text(saved != nil ? L("\(label)に上書き", "Overwrite \(label)") : L("\(label)に保存", "Save to \(label)"))
                                .font(.system(size: 11)).foregroundStyle(UI.sub)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 8).padding(.bottom, 14)
                HStack(spacing: 12) {
                    ToolButton(title: L("保存しないで切り替える", "Switch without saving")) {
                        store.set(next)
                        pending = nil
                        message = nil
                    }
                    Spacer()
                    Button(L("やめる", "Cancel")) { pending = nil }.font(.system(size: 13)).underline().foregroundStyle(UI.sub)
                }
            }
            .padding(18)
            .frame(width: 340)
            .background(UI.bg, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(UI.line))
            .padding(16)
        }
    }
}

/// 保存枠の見本（「12:00」をその見た目で）
struct SlotFace: View {
    let look: Appearance

    var body: some View {
        Text("12:00")
            .font(Font(FontRegistry.shared.font(look.font, weight: look.weight, size: 15)).monospacedDigit())
            .foregroundStyle(Color(hex: look.digit))
            .frame(maxWidth: .infinity).frame(height: 44)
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
            Text(L("太さ", "Weight")).foregroundStyle(UI.sub).frame(width: 114, alignment: .leading)
            Slider(value: $value, in: 100...900, step: 100) { editing in
                dragging = editing
                if !editing { commit(Int(value)) }
            }
            // 指で動かさない変え方（VoiceOver やキーボード）では「離した」が来ないので、変わった所で決める
            .onChange(of: value) { if !dragging, Int(value) != weight { commit(Int(value)) } }
            .tint(UI.text)
            .accessibilityLabel(L("太さ", "Weight"))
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
            Text(label).foregroundStyle(UI.sub).frame(width: 114, alignment: .leading)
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
        .padding(.leading, 124).padding(.bottom, 8)
    }
}
