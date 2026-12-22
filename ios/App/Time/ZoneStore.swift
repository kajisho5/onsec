import Foundation
import Observation
import OnSecCore

/// 時計に出す時刻の地域（初期は端末の地域）。見た目の設定とは別に保存する（Web の web/src/timeZone.ts と同じ）。
@MainActor
@Observable
final class ZoneStore {
    /// "device" か地域の名前（例 Asia/Tokyo）
    private(set) var choice: String
    /// デュアルゾーンの 2 つめの地域（地域の名前）
    private(set) var secondChoice: String
    /// 端末の地域が変わるたびに増える（画面を描き直すきっかけ）
    private(set) var deviceRevision = 0

    init() {
        choice = Zone.sanitize(UserDefaults.standard.string(forKey: Zone.storageKey))
        secondChoice = UserDefaults.standard.string(forKey: Zone.secondKey).flatMap { Zone.isValid($0) ? $0 : nil } ?? "UTC"
        // 端末の地域が変わったら（旅先など）、描き直す
        NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                NSTimeZone.resetSystemTimeZone()
                self.deviceRevision += 1
            }
        }
    }

    var zone: TimeZone {
        _ = deviceRevision
        return Zone.resolve(choice, deviceZone: .current)
    }

    var second: TimeZone { TimeZone(identifier: secondChoice) ?? .gmt }

    func setSecond(_ c: String) {
        guard Zone.isValid(c) else { return }
        secondChoice = c
        UserDefaults.standard.set(c, forKey: Zone.secondKey)
    }

    func set(_ c: String) {
        choice = Zone.sanitize(c)
        UserDefaults.standard.set(choice, forKey: Zone.storageKey)
    }
}
