import Foundation
import UniformTypeIdentifiers
import WebKit

/// アプリに同梱した時計の画面（ios/Web。CI で `npm run build` の dist をコピーしたもの）を onsec://app/ の住所で返す。
/// ネットから画面を読まないので、はじめて開くときも電波がいらない。時刻の問い合わせだけは時刻サーバーへ行く。
@MainActor
final class BundledWebHandler: NSObject, WKURLSchemeHandler {
    nonisolated static let scheme = "onsec"
    private let root: URL

    /// 同梱の画面に付けるセキュリティの決まり。Web の web/public/_headers と同じにし、時刻サーバーへの問い合わせだけを足す
    private let csp = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; font-src 'self' blob: data:; connect-src 'self' \(siteOrigin); media-src 'self' blob:; worker-src 'self' blob:; object-src 'none'; base-uri 'none'; form-action 'none'"

    init?(bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "Web", withExtension: nil) else { return nil }
        root = url.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let file = fileURL(for: url) else {
            respond(urlSchemeTask, status: 404, type: "text/plain; charset=utf-8", body: Data("not found".utf8))
            return
        }
        do {
            let data = try Data(contentsOf: file)
            respond(urlSchemeTask, status: 200, type: mimeType(of: file), body: data)
        } catch {
            respond(urlSchemeTask, status: 404, type: "text/plain; charset=utf-8", body: Data("not found".utf8))
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    /// 住所から同梱のファイルを探す。同梱の置き場の外（../ など）は返さない
    func fileURL(for url: URL) -> URL? {
        guard url.scheme == Self.scheme, url.host() == "app" else { return nil }
        var path = url.path(percentEncoded: false)
        if path.isEmpty || path.hasSuffix("/") { path += "index.html" }
        let file = root.appending(path: String(path.drop(while: { $0 == "/" }))).standardizedFileURL
        guard file.path.hasPrefix(root.path + "/") else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue else { return nil }
        return file
    }

    private func mimeType(of file: URL) -> String {
        switch file.pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/json"
        case "svg": return "image/svg+xml"
        case "txt": return "text/plain; charset=utf-8"
        default: return UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        }
    }

    private func respond(_ task: any WKURLSchemeTask, status: Int, type: String, body: Data) {
        let headers = [
            "Content-Type": type,
            "Content-Length": String(body.count),
            "Content-Security-Policy": csp,
            "X-Content-Type-Options": "nosniff",
            "Cache-Control": "no-cache",
        ]
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
        else {
            task.didFailWithError(URLError(.badURL))
            return
        }
        task.didReceive(response)
        task.didReceive(body)
        task.didFinish()
    }
}
