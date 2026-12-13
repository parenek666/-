import SwiftUI
import WebKit

enum SchoolEntry {
    static let student = URL(string: "https://sgo.cit73.ru/webapi/sso/esia/login?esia_permissions=1&esia_role=1")!
    static func shouldResume(expired: Bool, optedIn: Bool, attempted: Bool, active: Bool, blocked: Bool) -> Bool {
        expired && optedIn && !attempted && active && !blocked
    }
}

struct SchoolLogin: View {
    var student = false
    @State private var usePortal = false
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var status = "После входа откройте «Дневник»"
    @State private var request: Task<Void, Never>?
    @State private var failed = false
    @State private var revision = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    if request != nil { ProgressView() }
                    Text(status).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    if failed && request == nil {
                        Button("Повторить") {
                            failed = false
                            status = "Откройте «Дневник»"
                            revision += 1
                        }
                    }
                }.padding(.horizontal).padding(.vertical, 9).background(.bar)
                SchoolBrowser(student: student && !usePortal, connected: validate, error: { message in
                    guard request == nil else { return }
                    status = message
                    failed = true
                }).id(revision)
            }
            .navigationTitle("Сетевой город")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { request?.cancel(); dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if student && !usePortal {
                        Button("Все роли") {
                            usePortal = true; failed = false
                            status = "После входа откройте «Дневник»"
                            revision += 1
                        }.disabled(request != nil)
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .onAppear { store.schoolLoginActive = true }
        .onDisappear { request?.cancel(); store.schoolLoginActive = false }
    }

    private func validate(_ candidate: String) {
        guard request == nil else { return }
        status = "Обновляем расписание и задания…"
        failed = false
        request = Task { @MainActor in
            defer { request = nil }
            do {
                try await store.importDiary(candidate: candidate)
                if !Task.isCancelled { dismiss() }
            } catch {
                guard !Task.isCancelled else { return }
                status = error.localizedDescription
                failed = true
            }
        }
    }
}

struct SchoolBrowser: UIViewRepresentable {
    var student: Bool
    var connected: (String) -> Void
    var error: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        let content = WKUserContentController()
        if let url = Bundle.main.url(forResource: "SGOBridge", withExtension: "js"), let script = try? String(contentsOf: url) {
            content.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        content.add(context.coordinator, name: "synapseToken")
        c.userContentController = content
        let web = WKWebView(frame: .zero, configuration: c)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: student ? SchoolEntry.student : SGOService.base, cachePolicy: .reloadIgnoringLocalCacheData))
        return web
    }
    func updateUIView(_ web: WKWebView, context: Context) { context.coordinator.parent = self }
    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "synapseToken")
        web.uiDelegate = nil
        web.navigationDelegate = nil
        web.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        var parent: SchoolBrowser
        init(_ p: SchoolBrowser) { parent = p }
        func userContentController(_ content: WKUserContentController, didReceive message: WKScriptMessage) {
            let origin = message.frameInfo.securityOrigin
            guard message.frameInfo.isMainFrame, origin.protocol == "https", origin.host == SGOService.host,
                  origin.port == 0 || origin.port == 443,
                  let body = message.body as? [String: String], let at = body["at"],
                  (4..<4096).contains(at.utf8.count), at.utf8.allSatisfy({ (33...126).contains($0) }) else { return }
            parent.connected(at)
        }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            if ["https", "about"].contains(url.scheme?.lowercased() ?? "") { decisionHandler(.allow) }
            else {
                decisionHandler(.cancel)
                if action.targetFrame?.isMainFrame == true {
                    parent.error("Завершите подтверждение в Госуслугах и вернитесь к дневнику.")
                }
            }
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
            return nil
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.error("Сайт не открылся. " + error.localizedDescription) }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            parent.error("Страница остановлена. Откройте её повторно.")
        }
    }
}
