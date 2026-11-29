import SwiftUI
import WebKit

struct WebStudyView: View {
    @Binding var showMixerSheet: Bool

    @State private var urlInput = "https://ankiweb.net"
    @State private var activeURL = URL(string: "https://ankiweb.net")!
    @State private var reloadToken = UUID()

    private let bookmarks: [(title: String, url: String)] = [
        ("AnkiWeb", "https://ankiweb.net"),
        ("剑桥词典", "https://dictionary.cambridge.org"),
        ("有道词典", "https://m.youdao.com"),
        ("扇贝网页", "https://web.shanbay.com")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 地址栏
                HStack(spacing: 8) {
                    TextField("输入背单词/学习网站网址", text: $urlInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            navigateToInput()
                        }

                    Button("前往") {
                        navigateToInput()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)

                // 快捷书签
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(bookmarks, id: \.url) { item in
                            Button(item.title) {
                                urlInput = item.url
                                navigateToInput()
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }

                // 共享主 App 无闪避 AudioSession 的 WKWebView
                NoDuckingWebView(url: activeURL, reloadToken: reloadToken)
                    .ignoresSafeArea(edges: .bottom)
            }
            .navigationTitle("网页学习")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        AudioSessionManager.shared.configureNoDuckingSession()
                        reloadToken = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showMixerSheet = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
        }
    }

    private func navigateToInput() {
        AudioSessionManager.shared.configureNoDuckingSession()
        var text = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.hasPrefix("http://") && !text.hasPrefix("https://") {
            text = "https://" + text
        }
        if let url = URL(string: text) {
            activeURL = url
            urlInput = text
        }
    }
}

private struct NoDuckingWebView: UIViewRepresentable {
    let url: URL
    let reloadToken: UUID

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url?.absoluteString != url.absoluteString {
            webView.load(URLRequest(url: url))
        }
    }
}
