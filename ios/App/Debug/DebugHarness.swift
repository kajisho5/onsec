#if DEBUG
import Foundation
import OnSecCore

/// 開発用（Debug ビルドだけ。TestFlight・App Store のビルドには入らない）。
/// CI のシミュレーターで、画面の状態を記録し、画面写真の見た目を決める（ios/screenshots/run.sh が読む）。
/// - 起動引数 `-onsecAppearance <JSON を base64 にしたもの>`：見た目の設定を最初に入れる（UserDefaults の onsec.appearance.v1）。
///   JSON のままだと起動引数が plist として読まれてしまうため base64 にする
/// - 起動引数 `-onsec.orientation portrait|landscape`：向き（OrientationLock が UserDefaults から読む）
/// - 起動引数 `-onsecFloatTest YES`：開いて 8 秒後に「フロート表示」を押す（小窓の確認用）
@MainActor
enum DebugHarness {
    /// 見た目の設定を読む前に呼ぶ
    static func prepare() {
        guard let b64 = UserDefaults.standard.string(forKey: "onsecAppearance") else { return }
        guard let raw = Data(base64Encoded: b64), let json = String(data: raw, encoding: .utf8), Appearance.decode(raw) != nil else {
            log("error: 起動引数 onsecAppearance が読めません")
            return
        }
        UserDefaults.standard.set(json, forKey: AppearanceStore.key)
    }

    /// 起動引数 `-onsecOpen chrome|<PanelTab の名前>`：操作の行、または設定のその見出しを開いた状態にする（画面写真用）
    static var open: String? { UserDefaults.standard.string(forKey: "onsecOpen") }

    /// 起動引数 `-onsecHideNotes YES`：一時的なお知らせを出さない（App Store の画像用。シミュレーターは背景を描くのが遅く、負荷軽減のお知らせが写り込むため）
    static var hideNotes: Bool { UserDefaults.standard.bool(forKey: "onsecHideNotes") }

    static var floatTest: Bool { UserDefaults.standard.bool(forKey: "onsecFloatTest") }

    /// 起動引数 `-onsecStopwatchDemo running|stopped|store`：ストップウォッチを、記録の入った状態で開く（画面写真用。保存はしない）。
    /// store は計測中で、▲（合っていないときの記録）を入れない（App Store の画像用）
    static func stopwatchDemo(now: Double) -> Stopwatch? {
        guard let kind = UserDefaults.standard.string(forKey: "onsecStopwatchDemo") else { return nil }
        let mono = TimeService.mono(), ago = 202_700.0
        var w = Stopwatch()
        w.start(mono: mono - ago, wall: Date().timeIntervalSince1970 * 1000 - ago, clockMs: now - ago, trusted: true)
        w.lap(mono: mono - ago + 94_500, clockMs: now - ago + 94_500, trusted: true)
        w.lap(mono: mono - ago + 151_200, clockMs: now - ago + 151_200, trusted: kind == "store")
        if kind == "stopped" { w.stop(mono: mono, clockMs: now, trusted: true) }
        return w
    }

    static func log(_ s: String) {
        FileHandle.standardError.write(Data("onsec-debug \(s)\n".utf8))
    }

    /// 画面の状態を1行の JSON で記録する
    static func report(status: StatusText, synced: Bool, face: String, font: String) {
        let o: [String: Any] = ["level": status.level.rawValue, "status": status.text, "synced": synced, "face": face, "font": font]
        let data = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data()
        log("state \(String(decoding: data, as: UTF8.self))")
    }
}
#endif
