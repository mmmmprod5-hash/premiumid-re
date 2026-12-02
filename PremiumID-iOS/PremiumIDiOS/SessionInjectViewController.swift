import UIKit
import WebKit

class SessionInjectViewController: UIViewController, WKNavigationDelegate {
    let platform: String
    let platformInfo: (name: String, domain: String, url: String)
    let ls: [String: Any]
    let ss: [String: Any]
    var webView: WKWebView!
    var injected = false

    init(platform: String, platformInfo: (name: String, domain: String, url: String), ls: [String: Any], ss: [String: Any]) {
        self.platform = platform; self.platformInfo = platformInfo; self.ls = ls; self.ss = ss
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = platformInfo.name
        view.backgroundColor = .black
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        if let url = URL(string: platformInfo.url) { webView.load(URLRequest(url: url)) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !injected else { return }
        injected = true
        let lsData = (try? JSONSerialization.data(withJSONObject: ls)) ?? Data("{}".utf8)
        let ssData = (try? JSONSerialization.data(withJSONObject: ss)) ?? Data("{}".utf8)
        let lsStr = String(data: lsData, encoding: .utf8) ?? "{}"
        let ssStr = String(data: ssData, encoding: .utf8) ?? "{}"
        let js = """
        (function(){
          const ls=\(lsStr); const ss=\(ssStr);
          let n=0;
          for (const k in ls){ try{ localStorage.setItem(k, typeof ls[k]==='string'?ls[k]:JSON.stringify(ls[k])); n++; }catch(e){} }
          for (const k in ss){ try{ sessionStorage.setItem(k, typeof ss[k]==='string'?ss[k]:JSON.stringify(ss[k])); n++; }catch(e){} }
          return n;
        })();
        """
        webView.evaluateJavaScript(js) { result, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self.webView.reload()
            }
        }
    }
}
