import Observation
import UIKit

/// 画面の向き。iPhone では、開いたときは横。時計の画面のボタンで縦と横を切り替え、最後に選んだ向きを覚えておく。
/// iPad は複数のアプリを並べて使うと向きを固定できないため、固定しない（端末の向きに合わせる）。
enum ScreenOrientation: String {
    case landscape
    case portrait

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .landscape: .landscape
        case .portrait: .portrait
        }
    }
}

@MainActor
@Observable
final class OrientationLock {
    static let shared = OrientationLock()

    @ObservationIgnored private let key = "onsec.orientation"
    private(set) var current: ScreenOrientation

    /// 向きの固定を使える端末か（iPhone だけ）
    var isAvailable: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// アプリに許す向き。AppDelegate から聞かれる
    var mask: UIInterfaceOrientationMask { isAvailable ? current.mask : .all }

    private init() {
        current = UserDefaults.standard.string(forKey: key).flatMap(ScreenOrientation.init(rawValue:)) ?? .landscape
    }

    func set(_ orientation: ScreenOrientation) {
        current = orientation
        UserDefaults.standard.set(orientation.rawValue, forKey: key)
        apply()
    }

    /// 今の設定の向きへ画面を回す
    func apply() {
        guard isAvailable else { return }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            // 失敗の知らせは、画面の処理（メインスレッド）以外から届く。@Sendable にしてメインスレッド専用の扱いを外す
            // （外さないと、知らせが届いた時点でアプリが落ちる。シミュレーターで確認した）
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: current.mask)) { @Sendable error in
                NSLog("onsec: 画面の向きを変えられませんでした: %@", error.localizedDescription)
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.shared.mask
    }
}
