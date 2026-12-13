import Foundation
import Observation
import OnSecCore

/// 見た目の設定と、自分の設定（保存1〜3）。UserDefaults に Web と同じ形の JSON で保存する（Web の appearance/store.ts と同じキー）。
@MainActor
@Observable
final class AppearanceStore {
    static let key = "onsec.appearance.v1"
    static func slotKey(_ i: Int) -> String { "onsec.slot\(i).v1" }
    static let slotCount = 3

    private(set) var appearance: Appearance
    private(set) var slots: [Appearance?]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Self.read(defaults, Self.key) ?? .default
        slots = (0..<Self.slotCount).map { Self.read(defaults, Self.slotKey($0)) }
        // 読み込んだ書体ファイルを、もう一度使えるように登録する
        for a in [appearance] + slots.compactMap({ $0 }) {
            if case .file(let id, _, _) = a.font { _ = FileStore.registerFont(id) }
        }
    }

    private static func read(_ d: UserDefaults, _ key: String) -> Appearance? {
        // Web と同じく JSON の文字列で保存する（開発用の起動引数からも文字列で入る）
        guard let s = d.string(forKey: key) else { return nil }
        guard let a = Appearance.decode(Data(s.utf8)) else {
            print("onsec: 保存されていた見た目の設定（\(key)）が読めなかったため、初期値にしました")
            return nil
        }
        return a
    }

    private func write(_ a: Appearance, _ key: String) {
        defaults.set(String(decoding: a.encode(), as: UTF8.self), forKey: key)
    }

    func set(_ a: Appearance) {
        appearance = a
        write(a, Self.key)
        collectGarbage()
    }

    func saveSlot(_ i: Int, _ a: Appearance) {
        slots[i] = a
        write(a, Self.slotKey(i))
    }

    /// 今の見た目が、テンプレート・初期値・保存枠のどれかと同じか（＝切り替えても失われないか）
    func isKept(_ a: Appearance) -> Bool {
        if a.sameLook(.default) || Template.all.contains(where: { a.sameLook($0.value) }) { return true }
        return slots.contains { $0.map(a.sameLook) == true }
    }

    /// どの設定（今の設定・保存1〜3）からも使われていないファイル（読み込んだ書体・背景の画像）を消す
    private func collectGarbage() {
        var used = Set<String>()
        for a in [appearance] + slots.compactMap({ $0 }) {
            if case .image(let id, _) = a.background { used.insert(id) }
            if case .file(let id, _, _) = a.font { used.insert(id) }
        }
        FileStore.removeAll(except: used)
    }
}

/// 読み込んだ書体ファイルと背景の画像の置き場（アプリの中だけ。Application Support/onsec）
@MainActor
enum FileStore {
    static let maxBytes = 20 * 1024 * 1024

    static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("onsec", isDirectory: true)
    }

    static func newId(_ prefix: String) -> String { "\(prefix)-\(UUID().uuidString.lowercased())" }

    static func url(_ id: String) -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.first { $0.deletingPathExtension().lastPathComponent == id }
    }

    /// ファイルを写して保存する。拡張子は元のまま（書体の種類を見分けるのに使う）
    static func put(from src: URL, id: String) throws -> URL {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(id).appendingPathExtension(src.pathExtension.lowercased())
        try FileManager.default.copyItem(at: src, to: dest)
        return dest
    }

    /// 中身を保存する（背景の画像）
    static func put(data: Data, id: String, ext: String) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appendingPathComponent(id).appendingPathExtension(ext), options: .atomic)
    }

    static func removeAll(except used: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for f in files where !used.contains(f.deletingPathExtension().lastPathComponent) {
            do {
                try FileManager.default.removeItem(at: f)
            } catch {
                print("onsec: 使わないファイルを消せませんでした: \(f.lastPathComponent) \(error)")
            }
        }
    }

    /// 保存してある書体ファイルを登録する
    static func registerFont(_ id: String) -> Bool {
        guard let u = url(id) else {
            print("onsec: 読み込んだ書体ファイルが見つかりません: \(id)")
            return false
        }
        return FontRegistry.registerFile(u)
    }
}
