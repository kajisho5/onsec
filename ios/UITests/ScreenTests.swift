import UIKit
import XCTest

/// 実際に触って確かめるテスト。GitHub の Mac のシミュレーターで動かす（ios/screenshots/ui_tests.sh から呼ぶ）
final class ScreenTests: XCTestCase {
    private struct Shot: Decodable {
        let name: String
        let args: [String]
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// iPad を横にして、画面写真を撮る。simctl には端末を回す命令がないため、ここで回す。
    /// 撮る画面の一覧（ONSEC_PLAN）と書き出し先（ONSEC_OUT）は、Mac の中のファイルの場所で受け取る
    @MainActor
    func testWideShots() throws {
        let env = ProcessInfo.processInfo.environment
        let plan = try XCTUnwrap(env["ONSEC_PLAN"], "ONSEC_PLAN がありません")
        let out = URL(fileURLWithPath: try XCTUnwrap(env["ONSEC_OUT"], "ONSEC_OUT がありません"))
        let shots = try JSONDecoder().decode([Shot].self, from: Data(contentsOf: URL(fileURLWithPath: plan)))
        XCTAssertFalse(shots.isEmpty)
        for shot in shots {
            let app = XCUIApplication()
            app.launchArguments = shot.args
            app.launch()
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
            Thread.sleep(forTimeInterval: 8)
            // ストップウォッチの見本には、わざと「未同期時の記録」の印が付いたラップがある。同期の状態の行とは別なので除く
            let unsynced = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'Not synced' OR (label CONTAINS '未同期' AND NOT label CONTAINS '未同期時の記録')"))
            let found = unsynced.allElementsBoundByIndex.map(\.label)
            XCTAssertEqual(found, [], "\(shot.name): 時刻サーバーと同期できていません")
            let image = XCUIScreen.main.screenshot().image
            // 画素の並びが端末の持ち方のままのことがあるので、見えている向きで描き直す
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            format.opaque = true
            let png = UIGraphicsImageRenderer(size: image.size, format: format).pngData { _ in image.draw(at: .zero) }
            XCTAssertGreaterThan(image.size.width, image.size.height, "\(shot.name): 横向きになっていません")
            try png.write(to: out.appendingPathComponent("\(shot.name).png"))
            app.terminate()
        }
    }

    /// iPhone：左へ払うとストップウォッチ、右へ払うと時計に戻る
    @MainActor
    func testSwipeBetweenClockAndStopwatch() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-onsec.orientation", "portrait"]
        app.launch()
        let back = app.buttons["Clock"]
        XCTAssertFalse(back.waitForExistence(timeout: 5), "はじめは時計の画面のはず")
        app.swipeLeft()
        XCTAssertTrue(back.waitForExistence(timeout: 10), "左へ払ってもストップウォッチが開かない")
        XCTAssertTrue(app.buttons["Start"].exists)
        app.swipeRight()
        XCTAssertTrue(back.waitForNonExistence(timeout: 10), "右へ払っても時計に戻らない")
    }
}
