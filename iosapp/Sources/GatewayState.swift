import Foundation
import Combine
import AVFoundation
import Mobile

@MainActor
final class GatewayState: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var reachable = false
    @Published private(set) var bootError: String?
    @Published private(set) var webURL: URL?
    @Published private(set) var keepAliveNote: String?
    @Published var keepAlive = true {
        didSet {
            guard running, keepAlive != oldValue else { return }
            keepAliveNote = keepAlive ? BackgroundKeepAlive.shared.enable() : BackgroundKeepAlive.shared.disable()
        }
    }

    static let port = 3425
    static let baseURL = URL(string: "http://127.0.0.1:\(port)")!

    /// 网关在本进程只能起一次(上游 backendCtx 不可复用),停过就引导重开 App
    private var stoppedOnce = false
    /// 轮询 0.4s 一次,连续这么多次不通就放弃并给出错误
    private static let pollTries = 40
    private var pollFailures = 0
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
        if stoppedOnce {
            bootError = "网关已停止:请上滑关闭本 App 后重新打开,再启动网关"
            return
        }
        // gobind 生成的是 C 函数(MobileStart/MobileStop/MobileWebLink),
        // NSError** 在 Swift 里是显式 NSErrorPointer 参数(&err),不自动转 throws
        var err: NSError?
        _ = MobileStart("\(dataDir)|127.0.0.1:\(Self.port)", &err)
        if let e = err {
            bootError = e.localizedDescription
            return
        }
        running = true
        if keepAlive { keepAliveNote = BackgroundKeepAlive.shared.enable() }
        beginPolling()
    }

    func stop() {
        guard running else { return }
        running = false
        reachable = false
        webURL = nil
        pollTimer?.invalidate()
        pollTimer = nil
        keepAliveNote = BackgroundKeepAlive.shared.disable()
        // 关闭要等在途请求结束并存会话,可能超过一瞬:挪出主线程,别冻住 UI。
        // 之后本进程内不能再起(stoppedOnce),Go 侧同样会拒绝。
        if MobileRunning() {
            stoppedOnce = true
            Task.detached(priority: .userInitiated) {
                var err: NSError?
                _ = MobileStop(&err)
            }
        }
    }

    private func beginPolling() {
        pollFailures = 0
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
                    if let u = URL(string: MobileWebLink()) {
                        self.webURL = u
                    }
                    self.pollTimer?.invalidate()
                    self.pollTimer = nil
                } else {
                    self.pollFailures += 1
                    if self.pollFailures >= Self.pollTries {
                        self.bootError = "网关迟迟没有应答(\(Self.port) 端口),已放弃。请重开 App 再试"
                        self.stop()
                    }
                }
            }
        }
    }
}

/// 静音音频保活:后台时 AVAudioPlayer 播着 1 秒循环的静音,进程就不被挂起,
/// 网关才能继续应答(电量换在线;工具栏的「保活」开关可随时停)。
final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()
    private var player: AVAudioPlayer?

    /// 起保活,失败时返回给用户看的原因(会话/文件哪一环出问题,静默失败
    /// 的表现只会是"退后台网关就没响应",没法排查)
    func enable() -> String? {
        guard player == nil else { return nil }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return "保活未生效(音频会话:\(error.localizedDescription))"
        }
        guard let url = Bundle.main.url(forResource: "silence", withExtension: "wav") else {
            return "保活未生效(包里没有 silence.wav)"
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = 0.0
            p.prepareToPlay()
            p.play()
            player = p
        } catch {
            return "保活未生效(播放器:\(error.localizedDescription))"
        }
        return nil
    }

    /// 停保活,失败时返回原因。没起过就不去动音频会话。
    func disable() -> String? {
        guard player != nil else { return nil }
        player?.stop()
        player = nil
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            return "保活停止不完全(音频会话:\(error.localizedDescription))"
        }
        return nil
    }
}
