import SwiftUI
import WebKit
import UIKit

struct WebPlayerScreen: View {
    let urlString: String
    let title: String
    let onClose: () -> Void
    var sources: [PlaySource] = []
    var currentIndex: Int = 0
    var onSelectSource: ((Int) -> Void)? = nil
    var onStreamDetected: ((String) -> Void)? = nil
    var switchLabel: String? = nil
    var onSwitch: (() -> Void)? = nil

    @State private var reloadToken = 0
    @State private var isLoading = true
    @State private var detectedStream: String? = nil
    @State private var adBlockedCount = 0
    @AppStorage("xtv_auto_open_captured_stream") private var autoOpenCapturedStream = true

    private static func isPlayableMediaURL(_ raw: String) -> Bool {
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else { return false }
        let path = url.path.lowercased()
        return [".m3u8", ".mp4", ".m4v", ".mov"].contains { path.hasSuffix($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Dedicated top bar ABOVE the WebView — ZERO overlap with website server bars!
            HStack(spacing: 9) {
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.custom("Tajawal-Bold", size: 13))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(adBlockedCount > 0 ? "مشغل XTV BOX • حُجب \(adBlockedCount) إعلان" : "مشغل XTV BOX • مدمج")
                        .font(.custom("Tajawal-Medium", size: 10))
                        .foregroundColor(Palette.dim)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if sources.count > 1, let onSelect = onSelectSource {
                    Menu {
                        ForEach(sources.indices, id: \.self) { i in
                            Button {
                                onSelect(i)
                            } label: {
                                if i == currentIndex {
                                    Label(sources[i].label, systemImage: "checkmark")
                                } else {
                                    Text(sources[i].label)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "slider.horizontal.3")
                            Text(sources.indices.contains(currentIndex) ? sources[currentIndex].label : "المصدر")
                        }
                        .font(.custom("Tajawal-Bold", size: 11))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                } else if let label = switchLabel, let sw = onSwitch {
                    Button {
                        sw()
                    } label: {
                        Text(label)
                            .font(.custom("Tajawal-Bold", size: 11))
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Palette.accent))
                    }
                }

                Button {
                    detectedStream = nil
                    isLoading = true
                    reloadToken += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }

                if let u = URL(string: urlString) {
                    Button {
                        UIApplication.shared.open(u)
                    } label: {
                        Image(systemName: "safari")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(red: 0.05, green: 0.05, blue: 0.07))

            // Banner when a direct .m3u8 / .mp4 stream is sniffed from the embed page
            if let streamURL = detectedStream, let onUse = onStreamDetected {
                Button {
                    onUse(streamURL)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("تم التقاط البث المباشر — تشغيل بالمشغّل الأصلي")
                            .font(.custom("Tajawal-Bold", size: 12))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Palette.brand)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Web content area strictly BELOW top bar
            ZStack {
                Color.black
                WebView(
                    urlString: urlString,
                    reloadToken: reloadToken,
                    onLoadingChange: { loading in
                        isLoading = loading
                    },
                    onStreamFound: { stream in
                        guard detectedStream == nil, Self.isPlayableMediaURL(stream) else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            detectedStream = stream
                        }
                        if autoOpenCapturedStream {
                            onStreamDetected?(stream)
                        }
                    },
                    onAdBlocked: {
                        adBlockedCount += 1
                    }
                )

                if isLoading {
                    VStack(spacing: 10) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: Palette.accent2))
                            .scaleEffect(1.25)
                        Text("جاري تجهيز البث…")
                            .font(.custom("Tajawal-Bold", size: 12))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.72)))
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden(true)
    }
}

struct WebView: UIViewRepresentable {
    let urlString: String
    let reloadToken: Int
    var onLoadingChange: ((Bool) -> Void)? = nil
    var onStreamFound: ((String) -> Void)? = nil
    var onAdBlocked: (() -> Void)? = nil

    private static let snifferJS = """
    (function(){
      if (window.__xtvSnifferInstalled) return;
      window.__xtvSnifferInstalled = true;
      var reported = Object.create(null);
      function check(raw){
        if (!raw || typeof raw !== 'string') return;
        try {
          var u = new URL(raw, document.baseURI);
          if (u.protocol !== 'https:' && u.protocol !== 'http:') return;
          var path = u.pathname.toLowerCase();
          var isStream = /\\.(m3u8|mp4|m4v|mov)$/.test(path);
          var host = u.hostname.toLowerCase();
          var isAd = /(^|\\.)(doubleclick\\.net|googlesyndication\\.com|popads\\.net|popcash\\.net|propellerads\\.com|exoclick\\.com)$/.test(host);
          if (isStream && !isAd && !reported[u.href]) {
            reported[u.href] = true;
            try { window.webkit.messageHandlers.xtvStream.postMessage(u.href); } catch(e){}
          }
        } catch(e){}
      }
      function scan(){
        try {
          var vids = document.querySelectorAll('video, video source');
          for (var i = 0; i < vids.length; i++) {
            check(vids[i].currentSrc || vids[i].src || vids[i].getAttribute('src'));
          }
          if (window.performance && performance.getEntriesByType) {
            var res = performance.getEntriesByType('resource');
            for (var j = 0; j < res.length; j++) check(res[j].name);
          }
        } catch(e){}
      }
      scan();
      setInterval(scan, 1000);
      document.addEventListener('play', scan, true);
      document.addEventListener('loadedmetadata', scan, true);
      document.addEventListener('DOMContentLoaded', scan);
    })();
    """

    private func makeRequest(_ url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        let host = (url.host ?? "").lowercased()
        if host.contains("mismari") || host.contains("embedmaster") {
            req.setValue("https://tv.mismari.com/", forHTTPHeaderField: "Referer")
            req.setValue("https://tv.mismari.com", forHTTPHeaderField: "Origin")
        }
        return req
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let ucc = WKUserContentController()
        let userScript = WKUserScript(source: Self.snifferJS, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        ucc.addUserScript(userScript)
        ucc.add(context.coordinator, name: "xtvStream")
        config.userContentController = ucc

        let view = WKWebView(frame: .zero, configuration: config)
        view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        view.backgroundColor = .black
        view.isOpaque = false
        view.allowsBackForwardNavigationGestures = true
        view.scrollView.isScrollEnabled = true
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        if let url = URL(string: urlString) {
            view.load(makeRequest(url))
            context.coordinator.lastToken = reloadToken
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.onLoadingChange = onLoadingChange
        context.coordinator.onStreamFound = onStreamFound
        context.coordinator.onAdBlocked = onAdBlocked
        if context.coordinator.lastToken != reloadToken {
            context.coordinator.lastToken = reloadToken
            if let url = URL(string: urlString) {
                uiView.load(makeRequest(url))
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onLoadingChange: onLoadingChange,
            onStreamFound: onStreamFound,
            onAdBlocked: onAdBlocked
        )
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var lastToken = -1
        var onLoadingChange: ((Bool) -> Void)?
        var onStreamFound: ((String) -> Void)?
        var onAdBlocked: (() -> Void)?

        // Match complete host names (or their subdomains) to avoid blocking
        // unrelated sites whose names merely contain an advertising keyword.
        private static let blockedHosts = [
            "popads.net", "popcash.net", "propellerads.com", "exoclick.com",
            "doubleclick.net", "googlesyndication.com", "adsterra.com",
            "clickadu.com", "juicyads.com", "hilltopads.net", "monetag.com",
            "ad-maven.com", "onclkds.com", "tsyndicate.com"
        ]

        private func isBlockedAdHost(_ host: String) -> Bool {
            let normalized = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return Self.blockedHosts.contains { domain in
                normalized == domain || normalized.hasSuffix("." + domain)
            }
        }

        init(onLoadingChange: ((Bool) -> Void)?, onStreamFound: ((String) -> Void)?, onAdBlocked: (() -> Void)?) {
            self.onLoadingChange = onLoadingChange
            self.onStreamFound = onStreamFound
            self.onAdBlocked = onAdBlocked
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "xtvStream", let urlStr = message.body as? String else { return }
            DispatchQueue.main.async {
                self.onStreamFound?(urlStr)
            }
        }

        // Block popup windows / ad new-tab hijacks
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // Some legitimate players open their video page in target=_blank.
            // Keep ordinary web links inside this player, and reject only known ad hosts.
            guard let url = navigationAction.request.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                return nil
            }
            let host = url.host ?? ""
            guard !isBlockedAdHost(host) else {
                DispatchQueue.main.async { self.onAdBlocked?() }
                return nil
            }
            webView.load(URLRequest(url: url))
            return nil
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = (url.scheme ?? "").lowercased()
            if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" {
                // Unsupported app/deep links are not ad-block events.
                decisionHandler(.cancel)
                return
            }
            let host = url.host ?? ""
            if isBlockedAdHost(host) {
                DispatchQueue.main.async { self.onAdBlocked?() }
                decisionHandler(.cancel)
                return
            }
            let path = url.path.lowercased()
            if [".m3u8", ".mp4", ".m4v", ".mov"].contains(where: { path.hasSuffix($0) }) {
                DispatchQueue.main.async {
                    self.onStreamFound?(url.absoluteString)
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { self.onLoadingChange?(true) }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.onLoadingChange?(false) }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.onLoadingChange?(false) }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.onLoadingChange?(false) }
        }
    }
}
