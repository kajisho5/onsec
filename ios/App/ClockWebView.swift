import SwiftUI
import WebKit

/// 開く住所。画面のファイルはアプリに同梱していて、BundledWebHandler が返す
let clockURL = URL(string: "\(BundledWebHandler.scheme)://app/")!
/// 時刻サーバーと、プライバシーポリシー・サポートのページがある住所
let siteOrigin = "https://onsec.kajisho5.workers.dev"

@MainActor
@Observable
final class WebModel {
    enum State: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    var state: State = .loading
    weak var webView: WKWebView?

    func reload() {
        state = .loading
        webView?.load(URLRequest(url: clockURL))
    }
}

struct ClockWebView: UIViewRepresentable {
    let model: WebModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let handler = BundledWebHandler()
        if let handler { config.setURLSchemeHandler(handler, forURLScheme: BundledWebHandler.scheme) }
        #if DEBUG
        DebugHarness.shared.install(on: config)
        #endif
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()
        // 時計の画面の「縦にする／横にする」ボタンから向きを変える窓口（iPhone だけ。iPad では出さない）
        if OrientationLock.shared.isAvailable {
            config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "onsecOrientation")
        }
        // フロート表示（本体のピクチャ・イン・ピクチャ）の窓口。対応していない端末では窓口を作らない（画面にボタンが出ない）
        if ClockPip.shared.isSupported {
            config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "onsecFloat")
        }

        // 電池の残量を読む窓口（iPhone の Safari には残量を読む機能がないため、アプリが答える）
        config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "onsecBattery")
        UIDevice.current.isBatteryMonitoringEnabled = true

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(named: "LaunchBackground")
        web.scrollView.backgroundColor = UIColor(named: "LaunchBackground")
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        // 2本指で拡大させない（時計の画面に拡大は不要）
        web.scrollView.minimumZoomScale = 1
        web.scrollView.maximumZoomScale = 1
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsBackForwardNavigationGestures = false
        web.navigationDelegate = context.coordinator
        model.webView = web
        if handler == nil {
            // 同梱の画面が見つからない＝ビルドの手順の誤り。開けないことを画面で知らせる（画面の更新中に状態を変えないよう、次の回で）
            Task { @MainActor in model.state = .failed("アプリに時計の画面が入っていません（ビルドの誤り）。") }
            return web
        }
        web.load(URLRequest(url: clockURL))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
        let model: WebModel
        init(model: WebModel) { self.model = model }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // ページを読むたびに WebKit が拡大の設定を戻すため、読み込み後にも止める
            webView.scrollView.pinchGestureRecognizer?.isEnabled = false
            model.state = .loaded
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            fail(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            fail(error)
        }

        /// 同梱の画面の外へは移らない（プライバシーポリシーなどの https のページは Safari で開く）
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.scheme == BundledWebHandler.scheme || url.scheme == "about" || url.scheme == "blob" { return .allow }
            if url.scheme == "https" || url.scheme == "mailto" {
                await UIApplication.shared.open(url)
            }
            return .cancel
        }

        /// 画面の向き（onsecOrientation）、フロート表示（onsecFloat）、電池の残量（onsecBattery）の窓口
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
            guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.scheme == BundledWebHandler.scheme,
                  let body = message.body as? [String: Any], let action = body["action"] as? String
            else { return (nil, "受け付けない呼び出しです") }
            if message.name == "onsecFloat" { return await floatMessage(action: action, body: body) }
            if message.name == "onsecBattery" {
                guard action == "get" else { return (nil, "受け付けない呼び出しです") }
                return (Self.battery(), nil)
            }
            return orientationMessage(action: action, body: body)
        }

        /// フロート表示。{action: "update", params} で時刻と色を渡し、{action: "toggle", params} で開閉して "open" / "closed" を返す
        private func floatMessage(action: String, body: [String: Any]) async -> (Any?, String?) {
            guard let raw = body["params"] as? [String: Any] else { return (nil, "受け付けない呼び出しです") }
            do {
                let params = try ClockPip.Params(raw)
                switch action {
                case "update":
                    ClockPip.shared.update(params)
                    return (nil, nil)
                case "toggle":
                    return (try await ClockPip.shared.toggle(params), nil)
                default:
                    return (nil, "受け付けない呼び出しです")
                }
            } catch {
                return (nil, error.localizedDescription)
            }
        }

        /// 画面の向き。{action: "get"} で今の向き、{action: "set", value: "portrait" | "landscape"} で変えた後の向きを返す
        private func orientationMessage(action: String, body: [String: Any]) -> (Any?, String?) {
            let lock = OrientationLock.shared
            switch action {
            case "get":
                return (lock.current.rawValue, nil)
            case "set":
                guard let value = body["value"] as? String, let next = ScreenOrientation(rawValue: value) else {
                    return (nil, "向きの値が正しくありません")
                }
                lock.set(next)
                return (lock.current.rawValue, nil)
            default:
                return (nil, "受け付けない呼び出しです")
            }
        }

        /// 電池の残量。{level: 0〜1, state: "charging" | "full" | "unplugged"}。分からないとき（シミュレーターなど）は NSNull
        static func battery() -> Any {
            let device = UIDevice.current
            let level = device.batteryLevel
            let state: String
            switch device.batteryState {
            case .charging: state = "charging"
            case .full: state = "full"
            case .unplugged: state = "unplugged"
            case .unknown: return NSNull()
            @unknown default: return NSNull()
            }
            guard level >= 0 else { return NSNull() }
            return ["level": Double(level), "state": state] as [String: Any]
        }

        /// WebView の中身が落ちたら開き直す（メモリ不足など）
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            model.reload()
        }

        private func fail(_ error: any Error) {
            let ns = error as NSError
            // 読み込み中に別の読み込みが始まったときの取り消しは失敗ではない
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
            model.state = .failed(
                "読み込みに失敗しました（\(ns.localizedDescription)）"
            )
        }
    }
}
