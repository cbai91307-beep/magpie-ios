# magpie-ios

[magpie](https://github.com/yetone/magpie) (MIT) 的 iOS 移植:官方 `nogui` 构建
(`CGO_ENABLED=0` 纯 Go,同 Termux 版)用 gomobile 编进一个 SwiftUI 壳 App,
网关 + Web 面板在本机进程内,WKWebView 加载面板(带一次性 `?k=` 登录 key)。

上游源码由 CI 按 `scripts/prepare.sh` 钉住的版本现拉(并把 macOS 专有的 cgo
文件换成上游自带的 no-cgo 兜底),本仓库只含移植层:

- `mobile/` — Go 壳包(`Start/Stop/WebLink/Running`,gobind 导出为 C 函数
  `MobileStart`/`MobileStop`/`MobileWebLink`/`MobileRunning`),在 magpie 源码树内编译
- `iosapp/` — SwiftUI 壳(XcodeGen 工程)+ 静音音频后台保活
- `.github/workflows/build-ios.yml` — macOS runner 出**未签名 ipa**(Actions artifact)

安装:用你现成 Apple ID 经 AltStore/Sideloadly/爱思助手签名侧载,7 天重签一次。

已知边界,都如实说:

- **网关每进程只能启动一次**(上游 internal/gui 的 backendCtx 停了就不可复用)。
  停止后再启动,App 会提示上滑重开;设置在磁盘上,重开即生效。
- **网关端口对本机所有 App 开放**:上游网关信任 loopback(无鉴权),iOS 不隔离
  127.0.0.1,同设备任意 App 可直连 127.0.0.1:3425 用网关。页面本身(3430)有
  登录 key 保护,不受影响。介意的话不要在里面配高敏感 key。
- **保活开着才后台在线**:退后台靠静音音频,工具栏「保活」可关;关了或被系统
  杀掉,网关就不再应答。

基于 upstream v0.1.4987。移植层与上游同样 MIT。
