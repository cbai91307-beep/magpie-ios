import Foundation
import Combine
import Mobile

@MainActor
final class GatewayState: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var reachable = false
    @Published private(set) var bootError: String?
    @Published private(set) var webURL: URL?
    @Published var keepAlive = true

    static let port = 3425
    static let baseURL = URL(string: "http://127.0.0.1:\(port)")!

    private var pollTimer: Timer?

    private var dataDir: String {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("magpie", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.path
    }

    func start() {
        guard !running else { return }
        bootError = nil
        do {
            // spec 格式: "<数据目录>|<监听地址>"，Go 侧在 mobile.Start 里拆
            try Mobile.start("\(dataDir)|127.0.0.1:\(Self.port)")
            running = true
            if keepAlive { BackgroundKeepAlive.shared.enable() }
            beginPolling()
        } catch {
            bootError = String(describing: error)
        }
    }

    func stop() {
        _ = try? Mobile.stop()
        running = false
        reachable = false
        webURL = nil
        pollTimer?.invalidate()
        pollTimer = nil
        BackgroundKeepAlive.shared.disable()
    }

    private func beginPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.reachable else { return }
                var req = URLRequest(url: Self.baseURL, cachePolicy: .reloadIgnoringLocalCacheData)
                req.timeoutInterval = 2
                let result = try? await URLSession.shared.data(for: req)
                if result != nil {
                    self.reachable = true
                    // 面板地址带一次性登录 key(?k=…)，加载即种 cookie
                    if let link = Mobile.webLink(), let u = URL(string: link) {
                        self.webURL = u
                    }
                    self.pollTimer?.invalidate()
                    self.pollTimer = nil
                }
            }
        }
    }
}

final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()
    private var player: AVAudioPlayer?

    func enable() {
        guard player == nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)
        if let url = Bundle.main.url(forResource: "silence", withExtension: "wav"),
           let p = try? AVAudioPlayer(contentsOf: url) {
            p.numberOfLoops = -1
            p.volume = 0.0
            p.play()
            player = p
        }
    }

    func disable() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
