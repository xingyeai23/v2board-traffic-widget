import Foundation
import WebKit
import AppKit
import Combine
import WidgetKit

@MainActor
final class TrafficFetcher: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    @Published var dailyItems: [DailyTrafficItem] = []
    @Published var subscription: SubscriptionSummary?
    @Published var syncState: SyncState = .idle
    @Published var hoveredDayId: String?
    @Published var showSettings: Bool = false

    @Published var panelURL: String {
        didSet { UserDefaults.standard.set(panelURL, forKey: "panel_url") }
    }
    @Published var email: String {
        didSet { UserDefaults.standard.set(email, forKey: "panel_email") }
    }
    @Published var password: String {
        didSet { UserDefaults.standard.set(password, forKey: "panel_password") }
    }

    var onSyncSuccess: (() -> Void)?
    var onNeedsInteractiveChallenge: (() -> Void)?

    private(set) var webView: WKWebView!
    private var authToken: String?
    private var refreshTimer: Timer?
    private var isFetchingAPI = false
    private var hasAttemptedLogin = false
    private var hasAutoOpenedChallengeInCycle = false

    private var targetURL: URL? {
        let trimmed = panelURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return nil }
        let base = trimmed.hasPrefix("http") ? trimmed : "https://\(trimmed)"
        return URL(string: "\(base)/#/traffic")
    }

    private var targetHost: String? { targetURL?.host }

    override init() {
        self.panelURL = UserDefaults.standard.string(forKey: "panel_url") ?? ""
        self.email = UserDefaults.standard.string(forKey: "panel_email") ?? ""
        self.password = UserDefaults.standard.string(forKey: "panel_password") ?? ""
        super.init()
        loadCachedState()
        setupWebView()
        if panelURL.isEmpty || email.isEmpty || password.isEmpty {
            showSettings = true
            syncState = .unconfigured
        }
        startAutoRefresh()
    }

    private func setupWebView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(self, name: "panelBridge")

        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 700), configuration: config)
        webView.navigationDelegate = self
    }

    func startAutoRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        guard let _ = targetURL, !email.isEmpty, !password.isEmpty else {
            syncState = .unconfigured
            return
        }

        let shouldReloadPage: Bool
        switch syncState {
        case .needsChallenge, .error: shouldReloadPage = true
        default: shouldReloadPage = false
        }

        syncState = .loading("正在同步...")
        hasAttemptedLogin = false
        isFetchingAPI = false
        hasAutoOpenedChallengeInCycle = false

        if !shouldReloadPage, let host = targetHost, webView.url?.host == host, authToken != nil {
            fetchTrafficViaJS()
        } else {
            forceReloadForChallenge()
        }
    }

    func forceReloadForChallenge() {
        guard let url = targetURL else { syncState = .unconfigured; return }
        syncState = .loading("正在连接面板...")
        hasAttemptedLogin = false
        if let host = targetHost, webView.url?.host == host {
            webView.reloadFromOrigin()
        } else {
            webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        }
    }

    func reloadFullPage() {
        authToken = nil
        hasAutoOpenedChallengeInCycle = false
        loadCachedState()
        forceReloadForChallenge()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.inspectPageState()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        syncState = .error("加载失败: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        syncState = .error("网络错误: \(error.localizedDescription)")
    }

    private func inspectPageState() {
        let js = """
        (function() {
            const token = localStorage.getItem('authorization') || localStorage.getItem('auth_data') || localStorage.getItem('token') || '';
            const hasLoginInput = !!document.querySelector('input[type="email"], input[type="password"], input[placeholder*="邮箱"]');
            return { token, hasLoginInput };
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self, let dict = result as? [String: Any] else { return }
            let storedToken = dict["token"] as? String ?? ""
            let hasLoginInput = dict["hasLoginInput"] as? Bool ?? false

            if !storedToken.isEmpty {
                self.authToken = storedToken
                self.fetchTrafficViaJS()
            } else if hasLoginInput && !self.hasAttemptedLogin {
                self.hasAttemptedLogin = true
                self.performLoginViaJS()
            } else {
                self.syncState = .needsChallenge("请打开网页完成验证与登录")
                if !self.hasAutoOpenedChallengeInCycle {
                    self.hasAutoOpenedChallengeInCycle = true
                    self.onNeedsInteractiveChallenge?()
                }
            }
        }
    }

    private func performLoginViaJS() {
        syncState = .loading("正在登录账号...")
        let escEmail = email.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
        let escPass = password.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")

        let js = """
        (async function() {
            try {
                const setVal = (el, val) => {
                    if (!el || el.value) return;
                    const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
                    setter.call(el, val);
                    el.dispatchEvent(new Event('input', { bubbles: true }));
                };
                setVal(document.querySelector('input[type="email"], input[placeholder*="邮箱"]'), '\(escEmail)');
                setVal(document.querySelector('input[type="password"], input[placeholder*="密码"]'), '\(escPass)');

                const res = await fetch('/api/v1/passport/auth/login', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ email: '\(escEmail)', password: '\(escPass)' })
                });
                const text = await res.text();
                window.webkit.messageHandlers.panelBridge.postMessage({ type: 'login_result', payload: { status: res.status, body: text } });
            } catch (e) {
                window.webkit.messageHandlers.panelBridge.postMessage({ type: 'login_error', payload: e.toString() });
            }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func fetchTrafficViaJS() {
        guard !isFetchingAPI else { return }
        isFetchingAPI = true
        syncState = .loading("正在同步流量数据...")

        let token = authToken ?? ""
        let escapedToken = token.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")

        let js = """
        (async function() {
            const headers = {};
            const tk = '\(escapedToken)' || localStorage.getItem('authorization') || localStorage.getItem('auth_data') || localStorage.getItem('token') || '';
            if (tk) headers['Authorization'] = tk;
            try {
                const r1 = await fetch('/api/v1/user/stat/getTrafficLog', { headers });
                const t1 = await r1.text();
                window.webkit.messageHandlers.panelBridge.postMessage({ type: 'api_response', payload: { url: '/api/v1/user/stat/getTrafficLog', status: r1.status, body: t1 } });
            } catch (e) {}
            try {
                const r2 = await fetch('/api/v1/user/getSubscribe', { headers });
                const t2 = await r2.text();
                window.webkit.messageHandlers.panelBridge.postMessage({ type: 'api_response', payload: { url: '/api/v1/user/getSubscribe', status: r2.status, body: t2 } });
            } catch (e) {}
            window.webkit.messageHandlers.panelBridge.postMessage({ type: 'fetch_done', payload: true });
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: Any], let type = dict["type"] as? String else { return }
        switch type {
        case "login_result":
            if let payload = dict["payload"] as? [String: Any], let body = payload["body"] as? String {
                let status = payload["status"] as? Int ?? 200
                if status == 403 || body.contains("challenge-platform") || body.contains("正在进行安全验证") {
                    handleAPIResponse(url: "/api/v1/passport/auth/login", status: 403, body: body)
                } else {
                    handleLoginResponse(body: body)
                }
            }
        case "login_error":
            if let err = dict["payload"] as? String { syncState = .error("登录异常: \(err)") }
        case "api_response":
            if let payload = dict["payload"] as? [String: Any],
               let url = payload["url"] as? String,
               let status = payload["status"] as? Int,
               let body = payload["body"] as? String {
                handleAPIResponse(url: url, status: status, body: body)
            }
        case "fetch_done":
            isFetchingAPI = false
            if case .loading = syncState, !dailyItems.isEmpty { markSynced() }
        default: break
        }
    }

    private func markSynced() {
        syncState = .synced(Date())
        onSyncSuccess?()
    }

    private func handleLoginResponse(body: String) {
        guard let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            syncState = .error("登录响应解析失败")
            return
        }
        if let dataObj = json["data"] as? [String: Any],
           let token = (dataObj["auth_data"] as? String) ?? (dataObj["token"] as? String) {
            self.authToken = token
            let escaped = token.replacingOccurrences(of: "'", with: "\\'")
            webView.evaluateJavaScript("""
                localStorage.setItem('authorization', '\(escaped)');
                localStorage.setItem('auth_data', '\(escaped)');
                localStorage.setItem('token', '\(escaped)');
            """, completionHandler: nil)
            fetchTrafficViaJS()
        } else {
            let msg = (json["message"] as? String) ?? "请在网页中完成登录"
            syncState = .error(msg)
        }
    }

    private func handleAPIResponse(url: String, status: Int, body: String) {
        if status == 401 || status == 403 {
            let isChallengeBody = body.contains("Just a moment") || body.contains("请稍候") || body.contains("Verify you are human") || body.contains("正在进行安全验证") || body.contains("challenge-platform")
            if isChallengeBody {
                isFetchingAPI = false
                syncState = .needsChallenge("请打开网页完成验证与登录")
                if !hasAutoOpenedChallengeInCycle {
                    hasAutoOpenedChallengeInCycle = true
                    onNeedsInteractiveChallenge?()
                }
                return
            }
            if !hasAttemptedLogin {
                authToken = nil
                hasAttemptedLogin = true
                performLoginViaJS()
                return
            }
        }
        guard let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        if url.contains("auth/login") { handleLoginResponse(body: body); return }
        if url.contains("getTrafficLog") {
            if let list = json["data"] as? [[String: Any]] {
                parseTrafficLog(list)
                markSynced()
            }
        } else if url.contains("getSubscribe") {
            if let sub = json["data"] as? [String: Any] { parseSubscribe(sub) }
        }
    }

    private func parseTrafficLog(_ list: [[String: Any]]) {
        let dayKeyFormatter = DateFormatter(); dayKeyFormatter.dateFormat = "yyyy-MM-dd"; dayKeyFormatter.timeZone = .current
        let labelFormatter = DateFormatter(); labelFormatter.dateFormat = "MM/dd"; labelFormatter.timeZone = .current
        struct DayAccum { var billed: Int64 = 0; var up: Int64 = 0; var down: Int64 = 0; var rates: Set<String> = [] }
        var grouped: [String: DayAccum] = [:]

        for item in list {
            let ts = parseDouble(item["record_at"]) ?? parseDouble(item["created_at"]) ?? 0
            guard ts > 0 else { continue }
            let date = Date(timeIntervalSince1970: ts)
            let dayKey = dayKeyFormatter.string(from: date)
            let u = Int64(parseDouble(item["u"]) ?? 0)
            let d = Int64(parseDouble(item["d"]) ?? 0)
            let rate = parseDouble(item["server_rate"]) ?? 1.0
            let billed: Int64 = if let explicitTotal = parseDouble(item["total"]) ?? parseDouble(item["billed"]) {
                Int64(explicitTotal)
            } else {
                Int64((Double(u + d) * rate).rounded())
            }
            var acc = grouped[dayKey] ?? DayAccum()
            acc.billed += billed; acc.up += u; acc.down += d
            if rate != 1.0 { acc.rates.insert(String(format: "%.1fx", rate)) }
            grouped[dayKey] = acc
        }

        var mergedByDay: [String: DailyTrafficItem] = [:]
        for cached in loadCachedDailyItems() {
            mergedByDay[cached.id] = cached
        }
        for key in grouped.keys {
            guard let acc = grouped[key], let date = dayKeyFormatter.date(from: key) else { continue }
            let rateText = acc.rates.isEmpty ? nil : acc.rates.sorted().joined(separator: ",")
            mergedByDay[key] = DailyTrafficItem(id: key, dateLabel: labelFormatter.string(from: date), billedBytes: acc.billed, uploadBytes: acc.up, downloadBytes: acc.down, rateText: rateText)
        }

        let mergedList = Array(mergedByDay.keys.sorted(by: >).prefix(90)).compactMap { mergedByDay[$0] }
        self.dailyItems = mergedList
        saveCachedDailyItems(mergedList)
        publishSnapshotToWidget()
    }

    private var cacheKey: String {
        let host = (targetHost ?? "default").lowercased()
        let user = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "cached_daily_traffic_v1_\(host)_\(user)"
    }

    private func loadCachedDailyItems() -> [DailyTrafficItem] {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let items = try? JSONDecoder().decode([DailyTrafficItem].self, from: data) else {
            return []
        }
        return items
    }

    private func saveCachedDailyItems(_ items: [DailyTrafficItem]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
    }

    private func loadCachedState() {
        let cached = loadCachedDailyItems()
        self.dailyItems = cached
        if let snap = TrafficSnapshot.load(), !cached.isEmpty {
            self.subscription = snap.subscription
        }
        if !cached.isEmpty {
            publishSnapshotToWidget()
        }
    }

    private func parseSubscribe(_ sub: [String: Any]) {
        let u = Int64(parseDouble(sub["u"]) ?? 0)
        let d = Int64(parseDouble(sub["d"]) ?? 0)
        let transferEnable = Int64(parseDouble(sub["transfer_enable"]) ?? 0)
        let resetDay = sub["reset_day"] as? Int
        let expiredAt = parseDouble(sub["expired_at"]).map { Date(timeIntervalSince1970: $0) }
        self.subscription = SubscriptionSummary(usedBytes: u + d, totalBytes: transferEnable, resetDay: resetDay, expiredAt: expiredAt)
        publishSnapshotToWidget()
    }

    private func publishSnapshotToWidget() {
        let snap = TrafficSnapshot(updatedAt: Date(), dailyItems: dailyItems, subscription: subscription, statusMessage: nil)
        LocalSnapshotServer.shared.update(snapshot: snap)
        TrafficSnapshot.save(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func parseDouble(_ val: Any?) -> Double? {
        if let d = val as? Double { return d }
        if let i = val as? Int { return Double(i) }
        if let i64 = val as? Int64 { return Double(i64) }
        if let s = val as? String { return Double(s) }
        return nil
    }
}
