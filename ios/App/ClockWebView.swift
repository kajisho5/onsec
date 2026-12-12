import SwiftUI
import WebKit

/// 開く住所。WKAppBoundDomains（Info.plist）と同じ住所にすること
let clockURL = URL(string: "https://onsec.kajisho5.workers.dev/")!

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
        config.limitsNavigationsToAppBoundDomains = true
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()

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
        web.load(URLRequest(url: clockURL))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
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

        /// 時計の住所の外へは移らない（外の住所は Safari で開く）
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.host() == clockURL.host() || url.scheme == "about" || url.scheme == "blob" { return .allow }
            await UIApplication.shared.open(url)
            return .cancel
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
                ns.domain == NSURLErrorDomain && ns.code == NSURLErrorNotConnectedToInternet
                    ? "インターネットにつながっていません。"
                    : "読み込みに失敗しました（\(ns.localizedDescription)）"
            )
        }
    }
}
