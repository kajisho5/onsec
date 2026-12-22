import CoreText
import OnSecCore
import SwiftUI
import UniformTypeIdentifiers

/// 書体の一覧。先頭は時計に向く「おすすめ」。種類で絞り込み、数字の見本「17:38」で選ぶ。
/// 「その他」では、この端末の書体と、読み込んだ書体ファイルを使える
struct FontList: View {
    enum Filter: Hashable {
        case recommended, all, cat(FontCat), other

        var label: String {
            switch self {
            case .recommended: L("おすすめ", "Recommended")
            case .all: L("すべて", "All")
            case .cat(let c): c.label
            case .other: L("その他", "Other")
            }
        }

        static let choices: [Filter] = [.recommended, .all] + FontCat.allCases.map(Filter.cat) + [.other]
    }

    let store: AppearanceStore
    let short: Bool
    let insets: EdgeInsets

    @State private var filter = Filter.recommended
    @State private var localFonts: [String] = []
    @State private var message: String?
    @State private var importing = false

    private static let maxBytes = 20 * 1024 * 1024

    private var a: Appearance { store.appearance }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if short {
                HStack(spacing: 20) {
                    chips
                    weight.frame(width: 250).padding(.trailing, insets.trailing)
                }
                .frame(height: 40)
            } else {
                chips.frame(height: 44)
                weight.padding(.leading, insets.leading).padding(.trailing, insets.trailing)
            }
            if let message {
                Text(message).font(.system(size: 13)).foregroundStyle(UI.sub).padding(.leading, insets.leading).padding(.trailing, insets.trailing)
            }
            if filter == .other { otherButtons }
            Strip(short: short, insets: insets, minWidth: 128, selected: a.font.label) { tiles }
                .id(filter)
        }
        .onAppear {
            // いま使っている書体が「おすすめ」にないときは、それが入っている種類を開く
            switch a.font {
            case .bundled(let id):
                if !FontDef.recommended.contains(where: { $0.id == id }), let def = FontDef.find(id) { filter = .cat(def.cat) }
            case .local, .file: filter = .other
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.font]) { result in
            switch result {
            case .success(let url): importFont(url)
            case .failure(let e): message = L("書体ファイルを開けませんでした（\(e.localizedDescription)）", "Could not open the font file (\(e.localizedDescription))")
            }
        }
    }

    private var weight: some View {
        WeightRow(weight: a.weight) { w in
            var v = a
            v.weight = w
            store.set(v)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Filter.choices, id: \.self) { f in
                    let on = filter == f
                    Button { filter = f } label: {
                        Text(f.label)
                            .font(.system(size: 14, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Color(hex: "#0B0C0D") : UI.sub)
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(on ? UI.text : .clear, in: Capsule())
                            .overlay(Capsule().stroke(on ? UI.text : UI.button))
                            .frame(height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.leading, insets.leading).padding(.trailing, short ? 0 : insets.trailing)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("書体の種類", "Font categories"))
    }

    @ViewBuilder
    private var tiles: some View {
        switch filter {
        case .recommended: bundled(FontDef.recommended)
        case .all: bundled(FontDef.all)
        case .cat(let c): bundled(FontDef.all.filter { $0.cat == c })
        case .other: others
        }
    }

    private func bundled(_ fonts: [FontDef]) -> some View {
        ForEach(fonts) { f in tile(.bundled(f.id), name: f.displayName).id(FontChoice.bundled(f.id).label) }
    }

    private func tile(_ choice: FontChoice, name: String) -> some View {
        let on = a.font == choice
        return Button {
            var v = a
            v.font = choice
            store.set(v)
        } label: {
            VStack(spacing: 5) {
                Text("17:38")
                    .font(Font(FontRegistry.shared.font(choice, weight: a.weight, size: 32)))
                    .lineLimit(1).fixedSize().fitted()
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity).frame(height: short ? 50 : 58)
                    .background(UI.field, in: RoundedRectangle(cornerRadius: 12))
                    .tileFrame(on)
                TileName(text: name, on: on)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var otherButtons: some View {
        HStack(spacing: 8) {
            ToolButton(title: L("書体ファイルを読み込む", "Import a font file"), small: true) { importing = true }
            if localFonts.isEmpty {
                ToolButton(title: L("この端末の書体を出す", "Show device fonts"), small: true) { localFonts = FontRegistry.shared.deviceFamilies() }
            }
            // 使っていない読み込み済みの書体だけ消せる
            let removable = store.importedFonts.filter { store.canRemoveImported($0.id) }
            if !removable.isEmpty {
                Menu(L("削除", "Delete")) {
                    ForEach(removable) { f in
                        Button(f.label, role: .destructive) {
                            store.removeImported(f.id)
                            message = L("「\(f.label)」を消しました", "Deleted \(f.label)")
                        }
                    }
                }
                .font(.system(size: 14)).tint(UI.sub).frame(minWidth: 44, minHeight: 32)
            }
        }
        .padding(.leading, insets.leading)
    }

    @ViewBuilder
    private var others: some View {
        // 読み込んだ書体は、ほかの書体に切り替えても一覧に残す
        ForEach(store.importedFonts) { f in tile(f.choice, name: f.choice.label).id(f.choice.label) }
        let locals = Set(localFonts + (a.font.localFamily.map { [$0] } ?? [])).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        ForEach(locals, id: \.self) { fam in
            tile(.local(family: fam), name: fam).id(FontChoice.local(family: fam).label)
        }
    }

    /// 書体ファイルをアプリの中に写し、登録して選ぶ
    private func importFont(_ url: URL) {
        let bad = L("書体ファイルは .ttf .otf（20MBまで）を選んでください", "Choose a .ttf or .otf file (20 MB max)")
        guard ["ttf", "otf"].contains(url.pathExtension.lowercased()) else { message = bad; return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0, size <= Self.maxBytes else { message = bad; return }
        let id = FileStore.newId("font")
        let saved: URL
        do {
            saved = try FileStore.put(from: url, id: id)
        } catch {
            message = L("書体ファイルを保存できませんでした（\(error.localizedDescription)）", "Could not save the font file (\(error.localizedDescription))")
            return
        }
        guard let descs = CTFontManagerCreateFontDescriptorsFromURL(saved as CFURL) as? [CTFontDescriptor],
              let family = descs.first.flatMap({ CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }),
              FontRegistry.registerFile(saved)
        else {
            try? FileManager.default.removeItem(at: saved)
            message = L("この書体ファイルは読めませんでした", "Could not read this font file")
            return
        }
        var v = a
        v.font = .file(fileId: id, family: family, label: url.deletingPathExtension().lastPathComponent)
        store.set(v)
        message = nil
    }
}

extension FontChoice {
    var localFamily: String? {
        if case .local(let f) = self { return f }
        return nil
    }
}
