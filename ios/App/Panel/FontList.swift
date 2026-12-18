import CoreText
import OnSecCore
import SwiftUI
import UniformTypeIdentifiers

/// 書体の一覧（Web の panel.ts の renderFonts と同じ）。種類で絞り込み、数字の見本「17:38:29」で選ぶ。
/// 「すべて」のときだけ、この端末の書体と、読み込んだ書体ファイルを足せる
struct FontList: View {
    let store: AppearanceStore
    let onBack: () -> Void

    @State private var cat: FontCat?
    @State private var localFonts: [String] = []
    @State private var message: String?
    @State private var importing = false

    private static let sample = "17:38:29"
    private static let maxBytes = 20 * 1024 * 1024

    private var a: Appearance { store.appearance }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Button(L("← 見た目の設定に戻る", "← Back to Appearance"), action: onBack)
                    .font(.system(size: 13)).foregroundStyle(UI.sub).padding(.vertical, 4)
                chips.padding(.vertical, 4)
                if let message {
                    Text(message).font(.system(size: 12)).foregroundStyle(UI.sub).padding(.top, 2).padding(.bottom, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // 一覧の順（Web の FONTS と同じ）に並べ、種類が変わるところに見出しを入れる
                ForEach(Array(groups.enumerated()), id: \.offset) { _, g in
                    section(g.cat.label)
                    ForEach(g.fonts) { f in
                        fontRow(choice: .bundled(f.id), name: f.displayName, on: a.font == .bundled(f.id))
                    }
                }
                if cat == nil { others }
            }
            .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 24)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.font]) { result in
            switch result {
            case .success(let url): importFont(url)
            case .failure(let e): message = L("書体ファイルを開けませんでした（\(e.localizedDescription)）", "Could not open the font file (\(e.localizedDescription))")
            }
        }
    }

    private var groups: [(cat: FontCat, fonts: [FontDef])] {
        var out: [(cat: FontCat, fonts: [FontDef])] = []
        for f in FontDef.all where cat == nil || f.cat == cat {
            if out.last?.cat == f.cat { out[out.count - 1].fonts.append(f) } else { out.append((f.cat, [f])) }
        }
        return out
    }

    private var chips: some View {
        // 折り返して並べる（幅が狭いと2段になる）
        FlowLayout(spacing: 6) {
            chip(nil, L("すべて", "All"))
            ForEach(FontCat.allCases, id: \.self) { chip($0, $0.label) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("書体の種類", "Font categories"))
    }

    private func chip(_ c: FontCat?, _ label: String) -> some View {
        let on = cat == c
        return Button { cat = c } label: {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(on ? Color(hex: "#0B0C0D") : UI.sub)
                .padding(.horizontal, 11).padding(.vertical, 5)
                .background(on ? UI.text : .clear, in: Capsule())
                .overlay(Capsule().stroke(on ? UI.text : UI.button))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func section(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(UI.sub).padding(.top, 12).padding(.bottom, 8)
    }

    private func fontRow(choice: FontChoice, name: String, on: Bool) -> some View {
        Button {
            var v = a
            v.font = choice
            store.set(v)
        } label: {
            HStack(spacing: 12) {
                Text(Self.sample)
                    .font(Font(FontRegistry.shared.font(choice, weight: a.weight, size: 24)))
                    .lineLimit(1)
                    .frame(width: 168, alignment: .leading)
                    .clipped()
                Text(name).font(.system(size: 12.5)).foregroundStyle(on ? UI.text : UI.sub).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if on { Text("✓").font(.system(size: 14)) }
            }
            .frame(minHeight: 48)
            .padding(.vertical, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(UI.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var others: some View {
        section(L("ほかの書体", "Other fonts"))
        let locals = Set(localFonts + (a.font.localFamily.map { [$0] } ?? [])).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        ForEach(locals, id: \.self) { fam in
            fontRow(choice: .local(family: fam), name: L("\(fam)（この端末）", "\(fam) (this device)"), on: a.font == .local(family: fam))
        }
        // 読み込んだ書体は、ほかの書体に切り替えても一覧に残す。使っていないものだけ消せる
        ForEach(store.importedFonts) { f in
            HStack(spacing: 4) {
                fontRow(choice: f.choice, name: f.choice.label, on: a.font == f.choice)
                if store.canRemoveImported(f.id) {
                    Button(L("削除", "Delete")) {
                        store.removeImported(f.id)
                        message = L("「\(f.label)」を消しました", "Deleted \(f.label)")
                    }
                    .font(.system(size: 12)).underline().foregroundStyle(UI.sub)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(L("読み込んだ書体「\(f.label)」を消す", "Delete imported font \(f.label)"))
                }
            }
        }
        HStack(spacing: 8) {
            if localFonts.isEmpty {
                ToolButton(title: L("この端末の書体を一覧に出す", "Show fonts on this device"), small: true) {
                    localFonts = FontRegistry.shared.deviceFamilies()
                    message = L("\(localFonts.count)個の書体を一覧に足しました", "Added \(localFonts.count) fonts to the list")
                }
            }
            ToolButton(title: L("書体ファイルを読み込む", "Import a font file"), small: true) { importing = true }
        }
        .padding(.top, 12)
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

/// 横に並べ、入りきらなければ折り返す
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(bounds.width, subviews)
        for (i, p) in r.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += lineH + spacing
                lineH = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineH = max(lineH, size.height)
        }
        return (points, widest, y + lineH)
    }
}
