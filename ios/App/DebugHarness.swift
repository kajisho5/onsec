#if DEBUG
import Foundation
import WebKit

/// 開発用（Debug ビルドだけ。TestFlight・App Store のビルドには入らない）。
/// CI のシミュレーターで、画面の中で起きたエラーと状態を記録し、App Store 用の画面写真の見た目を決める。
/// - 起動引数 `-onsecAppearance <JSON を base64 にしたもの>`：見た目の設定を最初に入れる（localStorage の onsec.appearance.v1）。
///   JSON のままだと起動引数が plist として読まれてしまうため base64 にする
/// - 起動引数 `-onsec.orientation portrait|landscape`：向き（OrientationLock が UserDefaults から読む）
/// - 起動引数 `-onsecFloatTest YES`：開いて 8 秒後に「フロート表示」を押す（小窓の確認用）
@MainActor
final class DebugHarness: NSObject, WKScriptMessageHandler {
    static let shared = DebugHarness()

    func install(on config: WKWebViewConfiguration) {
        let ucc = config.userContentController
        ucc.add(self, contentWorld: .page, name: "onsecDebug")
        if let b64 = UserDefaults.standard.string(forKey: "onsecAppearance"),
           let raw = Data(base64Encoded: b64), let json = String(data: raw, encoding: .utf8),
           let literal = String(data: (try? JSONSerialization.data(withJSONObject: [json], options: [])) ?? Data(), encoding: .utf8) {
            ucc.addUserScript(WKUserScript(source: "localStorage.setItem('onsec.appearance.v1', \(literal)[0]);", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let probe = """
        (() => {
          const send = (kind, detail) => window.webkit.messageHandlers.onsecDebug.postMessage(kind + ': ' + String(detail));
          for (const level of ['warn', 'error']) {
            const orig = console[level].bind(console);
            console[level] = (...a) => { send('console.' + level, a.map(String).join(' ')); orig(...a); };
          }
          addEventListener('error', (e) => send('error', e.message + ' @' + e.filename + ':' + e.lineno));
          addEventListener('unhandledrejection', (e) => send('rejection', e.reason));
          document.addEventListener('securitypolicyviolation', (e) => send('csp', e.violatedDirective + ' ' + e.blockedURI));
          const report = () => send('state', JSON.stringify({
            status: document.querySelector('.clock-status')?.textContent,
            face: document.querySelector('.clock-face')?.textContent,
            canvases: document.querySelectorAll('canvas').length,
            fonts: [...document.fonts].filter((f) => f.status === 'loaded').map((f) => f.family),
            protocol: location.protocol,
          }));
          addEventListener('load', () => { setTimeout(report, 4000); setTimeout(report, 10000); });
        })();
        """
        ucc.addUserScript(WKUserScript(source: probe, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if UserDefaults.standard.bool(forKey: "onsecFloatTest") {
            let press = "addEventListener('load', () => setTimeout(() => { const b = document.querySelector('.float-btn'); window.webkit.messageHandlers.onsecDebug.postMessage('float-button: ' + (b ? 'found' : 'missing')); b?.click(); }, 8000));"
            ucc.addUserScript(WKUserScript(source: press, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        FileHandle.standardError.write(Data("onsec-debug \(message.body)\n".utf8))
    }
}
#endif
