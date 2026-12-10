import SwiftUI
import WebKit

struct SchoolBrowser: UIViewRepresentable {
    var connected: () -> Void
    var error: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration(); c.websiteDataStore = .default()
        let content = WKUserContentController()
        if let url = Bundle.main.url(forResource: "SGOBridge", withExtension: "js"), let script = try? String(contentsOf: url) {
            content.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        content.add(context.coordinator, name: "synapseToken"); c.userContentController = content
        let web = WKWebView(frame: .zero, configuration: c); web.navigationDelegate = context.coordinator; web.uiDelegate = context.coordinator
        web.load(URLRequest(url: SGOService.base)); return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "synapseToken")
    }
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        var parent: SchoolBrowser
        var didConnect = false
        init(_ p: SchoolBrowser) { parent = p }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard !didConnect, message.frameInfo.isMainFrame,
                  message.frameInfo.securityOrigin.protocol == "https",
                  message.frameInfo.securityOrigin.host == SGOService.host,
                  let body = message.body as? [String: String], let at = body["at"], at.count > 3, at.count < 4096 else { return }
            do { try Vault.save(at, key: "sgo-at"); didConnect = true; parent.connected() }
            catch { parent.error(error.localizedDescription) }
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            // ESIA can redirect to trusted identity providers for MFA. All HTTPS remains visible to the user.
            if ["https", "about"].contains(url.scheme?.lowercased() ?? "") { decisionHandler(.allow) }
            else { decisionHandler(.cancel); parent.error("Вход потребовал внешнее приложение. Заверши подтверждение в Госуслугах и вернись в SYNAPSE.") }
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }; return nil
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.error("Сайт не открылся: \(error.localizedDescription)") }
        }
    }
}
