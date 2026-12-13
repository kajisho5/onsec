import Observation
import OnSecCore
import UIKit

/// 電池の残量を見張る。残量が分からない端末（シミュレーターなど）では nil
@MainActor
@Observable
final class BatteryMonitor {
    private(set) var reading: BatteryReading?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        read()
        for name in [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.read() }
            }
        }
    }

    func read() {
        let d = UIDevice.current
        guard d.batteryLevel >= 0, d.batteryState != .unknown else {
            reading = nil
            return
        }
        reading = BatteryReading(level: Double(d.batteryLevel), charging: d.batteryState != .unplugged)
    }
}

/// 電池の残量の出し方の設定（UserDefaults のキー）
enum BatterySetting {
    static let key = "onsec.battery.always"
}
