import UIKit
import WebKit

class MainViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, WKUIDelegate {
    private var webView: WKWebView!
    private let platforms: [String: (name: String, domain: String, url: String)] = [
        "netflix": ("Netflix", ".netflix.com", "https://www.netflix.com/browse"),
        "crunchyroll": ("Crunchyroll", ".crunchyroll.com", "https://www.crunchyroll.com"),
        "prime": ("Prime Video", ".amazon.com", "https://www.primevideo.com"),
        "paramount": ("Paramount+", ".paramountplus.com", "https://www.paramountplus.com"),
        "viki": ("Rakuten Viki", ".viki.com", "https://www.viki.com"),
        "atresplayer": ("AtresPlayer", ".atresplayer.com", "https://www.atresplayer.com"),
        "hbomax": ("HBO Max", ".hbomax.com", "https://play.hbomax.com"),
        "appletv": ("Apple TV", ".apple.com", "https://tv.apple.com"),
        "hidive": ("HiDive", ".hidive.com", "https://www.hidive.com/home"),
        "disney": ("Disney+", ".disneyplus.com", "https://www.disneyplus.com/home")
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.047, green: 0.047, blue: 0.078, alpha: 1)
        title = "Premium ID"
        navigationController?.navigationBar.barStyle = .black
        navigationController?.navigationBar.tintColor = UIColor(red: 0.831, green: 0.686, blue: 0.216, alpha: 1)
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        ucc.add(self, name: "native")
        config.userContentController = ucc
        config.preferences.javaScriptEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.backgroundColor = .clear
        webView.isOpaque = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        loadPopup()
        NotificationCenter.default.addObserver(self, selector: #selector(onActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func onActive() {
        webView.evaluateJavaScript("window.__nativeCheckClipboard && window.__nativeCheckClipboard()")
    }

    private func loadPopup() {
        if let url = Bundle.main.url(forResource: "popup_ios", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else if let url = Bundle.main.url(forResource: "popup", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "native", let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "readClipboard":
            let text = UIPasteboard.general.string ?? ""
            let cb = body["cb"] as? String ?? ""
            let safe = jsEscape(text)
            webView.evaluateJavaScript("\(cb)('\(safe)')")
        case "openUrl":
            if let s = body["url"] as? String, let u = URL(string: s) { UIApplication.shared.open(u) }
        case "restoreSession":
            guard let platform = body["platform"] as? String,
                  let data = body["encryptedData"] as? String else { return }
            restoreSession(platform: platform, encryptedData: data)
        case "genNetflixTokens":
            let code = body["code"] as? String ?? ""
            let cb = body["cb"] as? String ?? ""
            genNetflixTokens(code: code, callback: cb)
        case "showMessage":
            let msg = body["message"] as? String ?? ""
            let alert = UIAlertController(title: "Premium ID", message: msg, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        default: break
        }
    }

    private func restoreSession(platform: String, encryptedData: String) {
        guard let decoded = Data(base64Encoded: encryptedData),
              let json = try? JSONSerialization.jsonObject(with: decoded) as? [String: Any] else {
            notify("Código inválido o corrupto", ok: false); return
        }
        let version = json["version"] as? String ?? ""
        if version == "V4", let cookiesStr = json["cookies"] as? String {
            restoreV4Cookies(platform: platform, cookiesStr: cookiesStr)
        } else if version == "V5", let cookiesFull = json["cookiesFull"] as? [[String: Any]] {
            restoreV5Cookies(platform: platform, cookiesFull: cookiesFull)
        } else if version == "V6" {
            restoreV6Storage(platform: platform, json: json)
        } else {
            notify("Versión de código no soportada: \(version)", ok: false)
        }
    }

    private func cookieStore() -> WKHTTPCookieStore { WKWebsiteDataStore.default().httpCookieStore }

    private func setCookie(_ props: [HTTPCookiePropertyKey: Any], group: DispatchGroup) {
        guard let c = HTTPCookie(properties: props) else { return }
        group.enter()
        cookieStore().setCookie(c) { group.leave() }
    }

    private func restoreV4Cookies(platform: String, cookiesStr: String) {
        guard let p = platforms[platform] else { notify("Plataforma no soportada", ok: false); return }
        let pairs = cookiesStr.components(separatedBy: "; ")
        let group = DispatchGroup()
        for pair in pairs {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            let name = String(pair[..<eq])
            let value = String(pair[pair.index(after: eq)...])
            let domains: [String]
            switch platform {
            case "prime": domains = [".amazon.com", ".primevideo.com"]
            case "appletv": domains = [".apple.com", ".tv.apple.com"]
            case "hbomax": domains = [".hbomax.com", ".max.com", "play.hbomax.com"]
            default: domains = [p.domain]
            }
            for d in domains {
                let host = d.hasPrefix(".") ? String(d.dropFirst()) : d
                var props: [HTTPCookiePropertyKey: Any] = [
                    .domain: d, .path: "/", .name: name, .value: value,
                    .secure: true, .expires: Date().addingTimeInterval(30*24*3600)
                ]
                props[.originURL] = "https://\(host)"
                setCookie(props, group: group)
            }
        }
        group.notify(queue: .main) {
            self.notify("Sesión restaurada para \(p.name)", ok: true)
            let vc = SessionInjectViewController(platform: platform, platformInfo: p, ls: [:], ss: [:])
            self.navigationController?.pushViewController(vc, animated: true)
        }
    }

    private func restoreV5Cookies(platform: String, cookiesFull: [[String: Any]]) {
        guard let p = platforms[platform] else { notify("Plataforma no soportada", ok: false); return }
        clearCookies(domains: [".hbomax.com", ".max.com", "play.hbomax.com", "hbomax.com", "max.com"]) { [weak self] in
            guard let self = self else { return }
            let group = DispatchGroup()
            for c in cookiesFull {
                guard let name = c["name"] as? String else { continue }
                let value = (c["value"] as? String) ?? String(describing: c["value"] ?? "")
                let domain = (c["domain"] as? String) ?? p.domain
                let path = (c["path"] as? String) ?? "/"
                let secure = (c["secure"] as? Bool) ?? true
                let host = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
                var props: [HTTPCookiePropertyKey: Any] = [
                    .domain: domain, .path: path, .name: name, .value: value,
                    .originURL: "https://\(host)"
                ]
                if secure { props[.secure] = true }
                if let exp = c["expirationDate"] as? Double { props[.expires] = Date(timeIntervalSince1970: exp) }
                self.setCookie(props, group: group)
            }
            group.notify(queue: .main) {
                self.notify("Cookies HBO restauradas", ok: true)
                let vc = SessionInjectViewController(platform: platform, platformInfo: p, ls: [:], ss: [:])
                self.navigationController?.pushViewController(vc, animated: true)
            }
        }
    }

    private func clearCookies(domains: [String], completion: @escaping () -> Void) {
        let store = cookieStore()
        store.getAllCookies { cookies in
            let group = DispatchGroup()
            for c in cookies {
                let d = c.domain.lowercased()
                if domains.contains(where: { d == $0.lowercased() || d.hasSuffix($0.lowercased()) || $0.lowercased().hasSuffix(d) }) {
                    group.enter()
                    store.delete(c) { group.leave() }
                }
            }
            group.notify(queue: .main, execute: completion)
        }
    }

    private func restoreV6Storage(platform: String, json: [String: Any]) {
        guard let p = platforms[platform] else { notify("Plataforma no soportada", ok: false); return }
        let ls = json["ls"] as? [String: Any] ?? [:]
        let ss = json["ss"] as? [String: Any] ?? [:]
        // Open target in WKWebView and inject
        let vc = SessionInjectViewController(platform: platform, platformInfo: p, ls: ls, ss: ss)
        navigationController?.pushViewController(vc, animated: true)
    }

    private func notify(_ msg: String, ok: Bool) {
        let safe = jsEscape(msg)
        webView?.evaluateJavaScript("window.__nativeStatus && window.__nativeStatus('\(safe)', \(ok ? "true":"false"))")
    }

    private func jsEscape(_ s: String) -> String {
        return s
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    // MARK: - Netflix tokens (portado de background.js / APK m28s)

    private func genNetflixTokens(code: String, callback: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let session = try self.parseNetflixSession(from: code)
                let result = try self.mintNetflixToken(session: session)
                let payload: [String: Any] = [
                    "ok": true,
                    "tokens": [
                        "phone": "https://www.netflix.com/unsupported?nftoken=\(result.token)",
                        "desktop": "https://www.netflix.com/browse?nftoken=\(result.token)",
                        "tv": "https://www.netflix.com/tv8?nftoken=\(result.token)"
                    ],
                    "expires": result.expires as Any
                ]
                self.sendCallback(callback, payload: payload)
            } catch {
                self.sendCallback(callback, payload: ["ok": false, "error": error.localizedDescription])
            }
        }
    }

    private struct NetflixSession { let netflixId: String; let secureNetflixId: String; let nfvdid: String }
    private struct NetflixToken { let token: String; let expires: Int64? }
    private enum NFError: LocalizedError {
        case invalid(String)
        var errorDescription: String? { if case .invalid(let m) = self { return m }; return "Error" }
    }

    private func parseNetflixSession(from text: String) throws -> NetflixSession {
        let t = text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard let range = t.range(of: "premium_id:netflix:") else { throw NFError.invalid("Formato inválido. Pegá un Premium ID de Netflix válido.") }
        let rest = String(t[range.lowerBound...])
        let parts = rest.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 5 else { throw NFError.invalid("Código incompleto") }
        let payload = parts.dropFirst(4).joined(separator: ":")
        guard let json = decodePayload(payload), let cookiesStr = json["cookies"] as? String else {
            throw NFError.invalid("No se pudieron leer cookies de Netflix")
        }
        var map: [String: String] = [:]
        for part in cookiesStr.split(separator: ";") {
            let s = String(part)
            guard let eq = s.firstIndex(of: "=") else { continue }
            let k = String(s[..<eq]).trimmingCharacters(in: .whitespaces)
            let v = String(s[s.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            map[k] = v
        }
        guard let nid = map["NetflixId"], !nid.isEmpty else { throw NFError.invalid("El Premium ID no contiene las cookies de sesión") }
        return NetflixSession(netflixId: nid, secureNetflixId: map["SecureNetflixId"] ?? "", nfvdid: map["nfvdid"] ?? "")
    }

    private func decodePayload(_ raw: String) -> [String: Any]? {
        let s = raw.replacingOccurrences(of: "[^A-Za-z0-9+/=]", with: "", options: .regularExpression)
        let maxTrim = min(s.count, 64)
        for trim in 0...maxTrim {
            let len = s.count - trim
            if len <= 0 { break }
            let prefix = String(s.prefix(len))
            guard let data = Data(base64Encoded: prefix) ?? Data(base64Encoded: padBase64(prefix)) else { continue }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return obj }
            if let str = String(data: data, encoding: .utf8),
               let d2 = str.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: d2) as? [String: Any] { return obj }
        }
        return nil
    }

    private func padBase64(_ s: String) -> String {
        let rem = s.count % 4
        return rem == 0 ? s : s + String(repeating: "=", count: 4 - rem)
    }

    private func mintNetflixToken(session: NetflixSession) throws -> NetflixToken {
        let config = "{\"gamesInTrailersEnabled\":\"false\",\"isTrailersEvidenceEnabled\":\"false\",\"cdsMyListSortEnabled\":\"true\",\"kidsBillboardEnabled\":\"true\",\"addHorizontalBoxArtToVideoSummariesEnabled\":\"false\",\"skOverlayTestEnabled\":\"false\",\"homeFeedTestTVMovieListsEnabled\":\"false\",\"baselineOnIpadEnabled\":\"true\",\"trailersVideoIdLoggingFixEnabled\":\"true\",\"postPlayPreviewsEnabled\":\"false\",\"bypassContextualAssetsEnabled\":\"false\",\"roarEnabled\":\"false\",\"useSeason1AltLabelEnabled\":\"false\",\"disableCDSSearchPaginationSectionKinds\":[\"searchVideoCarousel\"],\"cdsSearchHorizontalPaginationEnabled\":\"true\",\"searchPreQueryGamesEnabled\":\"true\",\"kidsMyListEnabled\":\"true\",\"billboardEnabled\":\"true\",\"useCDSGalleryEnabled\":\"true\",\"contentWarningEnabled\":\"true\",\"videosInPopularGamesEnabled\":\"true\",\"avifFormatEnabled\":\"false\",\"sharksEnabled\":\"true\"}"
        let esnRaw = "NFAPPL-02-IPHONE8%3D1-PXA-02026U9VV5O8AUKEAEO8PUJETCGDD4PQRI9DEB3MDLEMD0EACM4CS78LMD334MN3MQ3NMJ8SU9O9MVGS6BJCURM1PH1MUTGDPF4S4200"
        let esnDecoded = esnRaw.removingPercentEncoding ?? esnRaw
        var comps = URLComponents(string: "https://ios.prod.ftl.netflix.com/iosui/user/15.48")!
        comps.queryItems = [
            URLQueryItem(name: "appVersion", value: "15.48.1"),
            URLQueryItem(name: "config", value: config),
            URLQueryItem(name: "device_type", value: "NFAPPL-02-"),
            URLQueryItem(name: "esn", value: esnDecoded),
            URLQueryItem(name: "idiom", value: "phone"),
            URLQueryItem(name: "iosVersion", value: "15.8.5"),
            URLQueryItem(name: "isTablet", value: "false"),
            URLQueryItem(name: "languages", value: "en-US"),
            URLQueryItem(name: "locale", value: "en-US"),
            URLQueryItem(name: "maxDeviceWidth", value: "375"),
            URLQueryItem(name: "model", value: "saget"),
            URLQueryItem(name: "modelType", value: "IPHONE8-1"),
            URLQueryItem(name: "odpAware", value: "true"),
            URLQueryItem(name: "path", value: "[\"account\",\"token\",\"default\"]"),
            URLQueryItem(name: "pathFormat", value: "graph"),
            URLQueryItem(name: "pixelDensity", value: "2.0"),
            URLQueryItem(name: "progressive", value: "false"),
            URLQueryItem(name: "responseFormat", value: "json")
        ]
        guard let url = comps.url else { throw NFError.invalid("URL inválida") }
        var req = URLRequest(url: url, timeoutInterval: 25)
        var cookie = "NetflixId=\(session.netflixId.removingPercentEncoding ?? session.netflixId)"
        if !session.secureNetflixId.isEmpty { cookie += "; SecureNetflixId=\(session.secureNetflixId.removingPercentEncoding ?? session.secureNetflixId)" }
        if !session.nfvdid.isEmpty { cookie += "; nfvdid=\(session.nfvdid)" }
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        req.setValue("Argo/15.48.1 (iPhone; iOS 15.8.5; Scale/2.00)", forHTTPHeaderField: "User-Agent")
        req.setValue("1", forHTTPHeaderField: "x-netflix.request.attempt")
        req.setValue("15.48.1", forHTTPHeaderField: "x-netflix.context.app-version")
        req.setValue("15.48.1", forHTTPHeaderField: "x-netflix.client.appversion")
        req.setValue("phone", forHTTPHeaderField: "x-netflix.context.form-factor")
        req.setValue("375", forHTTPHeaderField: "x-netflix.context.max-device-width")
        req.setValue("argo", forHTTPHeaderField: "x-netflix.client.type")
        req.setValue(esnDecoded, forHTTPHeaderField: "x-netflix.client.ftl.esn")
        req.setValue("true", forHTTPHeaderField: "x-netflix.argo.translated")
        req.setValue("{\"path\":\"/nq/mobile/nqios/~15.48.0/user\",\"control_tag\":\"iosui_argo\"}", forHTTPHeaderField: "x-netflix.request.routing")
        req.setValue("2012.4", forHTTPHeaderField: "x-netflix.context.sdk-version")
        req.setValue("en-US", forHTTPHeaderField: "x-netflix.context.locales")
        req.setValue("argo", forHTTPHeaderField: "x-netflix.context.ui-flavor")
        req.setValue("2.0", forHTTPHeaderField: "x-netflix.context.pixel-density")
        req.setValue("", forHTTPHeaderField: "x-netflix.argo.abtests")
        req.setValue("", forHTTPHeaderField: "x-netflix.context.ab-tests")
        req.setValue("9", forHTTPHeaderField: "x-netflix.argo.nfnsm")
        req.setValue("en-US;q=1", forHTTPHeaderField: "accept-language")

        let sem = DispatchSemaphore(value: 0)
        var outData: Data?; var outErr: Error?; var outResp: URLResponse?
        URLSession.shared.dataTask(with: req) { d, r, e in outData = d; outResp = r; outErr = e; sem.signal() }.resume()
        _ = sem.wait(timeout: .now() + 30)
        if let e = outErr { throw e }
        guard let data = outData else { throw NFError.invalid("Sin respuesta de Netflix") }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NFError.invalid("Respuesta inválida de Netflix") }
        let value = obj["value"] as? [String: Any]
        let account = value?["account"] as? [String: Any]
        let tokenObj = account?["token"] as? [String: Any]
        let def = tokenObj?["default"] as? [String: Any]
        guard let token = def?["token"] as? String, !token.isEmpty else {
            throw NFError.invalid("Cuenta off, imposible generar TOKENS, intenta con otra.")
        }
        let expires: Int64? = (def?["expires"] as? NSNumber)?.int64Value ?? (def?["expires"] as? Int64)
        return NetflixToken(token: token, expires: expires)
    }

    private func sendCallback(_ cb: String, payload: [String: Any]) {
        guard !cb.isEmpty, let data = try? JSONSerialization.data(withJSONObject: payload), let json = String(data: data, encoding: .utf8) else { return }
        let safe = jsEscape(json)
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript("\(cb)('\(safe)')")
        }
    }
}
