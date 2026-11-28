import SwiftUI
import WebKit

struct LocalWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        return wv
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    // 只在刚创建时装载一次:工具栏开关这类界面状态变化会再走 updateUIView,
    // 不能因为它们把面板从头加载(用户在页面里的位置就丢了)
    final class Coordinator {
        var loaded = false
    }

    func updateUIView(_ wv: WKWebView, context: Context) {
        guard !context.coordinator.loaded else { return }
        context.coordinator.loaded = true
        wv.load(URLRequest(url: url))
    }
}

struct ContentView: View {
    @EnvironmentObject var gateway: GatewayState

    var body: some View {
        NavigationStack {
            Group {
                if gateway.running && gateway.reachable {
                    if let u = gateway.webURL {
                        LocalWebView(url: u)
                            .id(u)
                    } else {
                        ProgressView("面板准备中…")
                    }
                } else if gateway.running {
                    ProgressView("网关启动中…")
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "bird.fill")
                            .font(.system(size: 56))
                        Text("Magpie 移动版")
                            .font(.title2.bold())
                        if let err = gateway.bootError {
                            Text(err)
                                .foregroundStyle(.red)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                        }
                        Button {
                            gateway.start()
                        } label: {
                            Label("启动网关", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                }
            }
            .navigationTitle("magpie")
            .toolbar {
                // topBarTrailing 是 iOS 17 的;部署目标是 16,用 navigationBarTrailing
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Toggle("保活", isOn: $gateway.keepAlive)
                            .toggleStyle(.button)
                        if gateway.running {
                            Button(role: .destructive) {
                                gateway.stop()
                            } label: {
                                Image(systemName: "stop.fill")
                            }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let note = gateway.keepAliveNote {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
            }
        }
    }
}
