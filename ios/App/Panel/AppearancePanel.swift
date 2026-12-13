import OnSecCore
import SwiftUI
import UIKit

/// 見た目の設定（Web の web/src/appearance/panel.ts と同じ並び）。
/// 横長の画面では右に幅 380、縦長の画面では下に 62% の高さで出す。
/// まだ入れていないもの：背景の画像、背景エフェクト（3回目で入れる）。
struct AppearancePanel: View {
    static let sideWidth: CGFloat = 380

    let store: AppearanceStore
    let zones: ZoneStore
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message: String?
    @State private var showFonts = false
    /// 保存されていない見た目から切り替えるとき、先に保存するかを聞く
    @State private var pending: Appearance?

    private var a: Appearance { store.appearance }

    var body: some View {
        VStack(spacing: 0) {
            if showFonts {
                FontList(store: store, onBack: { showFonts = false })
            } else {
                HStack {
                    Text(L("見た目の設定", "Appearance")).font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Button(L("閉じる", "Close"), action: onClose)
                        .font(.system(size: 14))
                        .foregroundStyle(UI.sub)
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
            Picker("", selection: Binding(get: { a.hourFormat }, set: { v in set { $0.hourFormat = v } })) {
                ForEach(HourFormat.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        zoneRow

        colorRow(L("数字の色", "Digits"), \.digit)
        let ratio = Contrast.ratio(fg: a.digit, bg: a.backgroundColor)
        if ratio < Contrast.minimum {
            WarnLine(text: L(
                "背景との差が小さく、離れると読みにくい（\(String(format: "%.1f", ratio)) : 1。\(String(format: "%.1f", Contrast.minimum)) : 1 以上がめやす）",
                "Low contrast with the background; hard to read from a distance (\(String(format: "%.1f", ratio)) : 1; aim for \(String(format: "%.1f", Contrast.minimum)) : 1 or more)"
            ))
        }
        colorRow(L("区切り（:）の色", "Separator (:)"), \.separator)
        colorRow(L("補足の文字の色", "Secondary text"), \.sub)
        backgroundRow
        row(L("書体", "Font")) {
            Text(a.font.label).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
            ToolButton(title: L("一覧から選ぶ", "Choose"), small: true) { showFonts = true }
        }
        weightRow
        row(L("数字の切り替わり", "Digit transition")) {
            Picker("", selection: Binding(get: { a.transition }, set: { v in set { $0.transition = v } })) {
                ForEach(OnSecCore.Transition.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        if reduceMotion {
            note(L("端末の設定で動きを減らしているため、数字は瞬時に切り替えています", "Reduce Motion is on, so digits change instantly")).padding(.leading, 124)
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
            Picker("", selection: Binding(get: { a.display }, set: { v in set { $0.display = v } })) {
                Text(L("デジタル", "Digital")).tag(DisplayMode.digital)
                Text(L("アナログ", "Analog")).tag(DisplayMode.analog)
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
                Picker("", selection: Binding(get: { a.secondMotion }, set: { v in set { $0.secondMotion = v } })) {
                    Text(L("1秒ごと", "Tick")).tag(SecondMotion.tick)
                    Text(L("なめらか", "Sweep")).tag(SecondMotion.sweep)
                }
                .pickerStyle(.segmented).fixedSize()
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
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
            content()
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
            Picker("", selection: Binding(get: { zones.choice }, set: { zones.set($0) })) {
                Text(L("この端末の地域（\(Zone.label(.current, at: now))）", "This device (\(Zone.label(.current, at: now)))")).tag(Zone.device)
                ForEach(Zone.fixed, id: \.self) { z in Text(Zone.label(TimeZone(identifier: z)!, at: now)).tag(z) }
                Section(L("ほかの地域", "Other regions")) {
                    ForEach(Zone.others(), id: \.self) { z in Text(z.replacingOccurrences(of: "_", with: " ")).tag(z) }
                }
            }
            .pickerStyle(.menu).tint(UI.text).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func colorRow(_ label: String, _ key: WritableKeyPath<Appearance, String>) -> some View {
        row(label) {
            ColorPicker("", selection: Binding(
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

    /// 背景（1回目は色だけ。画像は3回目で入れる）
    private var backgroundRow: some View {
        row(L("背景", "Background")) {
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
            Spacer(minLength: 0)
        }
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
                Button(L("上書き", "Overwrite")) {
                    store.saveSlot(i, a)
                    message = L("保存\(i + 1)に上書きしました", "Overwrote slot \(i + 1)")
                }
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

    var body: some View {
        HStack(spacing: 10) {
            Text(L("太さ", "Weight")).foregroundStyle(UI.sub).frame(width: 114, alignment: .leading)
            Slider(value: $value, in: 100...900, step: 100) { editing in
                if !editing { commit(Int(value)) }
            }
            .tint(UI.text)
            .accessibilityLabel(L("太さ", "Weight"))
            Text("\(Int(value))").font(.system(size: 13).monospacedDigit()).frame(width: 40, alignment: .trailing)
        }
        .frame(minHeight: 48)
        .onAppear { value = Double(weight) }
        .onChange(of: weight) { value = Double(weight) }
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
