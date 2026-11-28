# magpie-ios

[magpie](https://github.com/yetone/magpie) (MIT) 的 iOS 移植:官方 `nogui` 构建
(`CGO_ENABLED=0` 纯 Go,同 Termux 版)用 gomobile 编进一个 SwiftUI 壳 App,
网关 + Web 面板在本机进程内,WKWebView 加载面板(带一次性 `?k=` 登录 key)。

上游源码由 CI 按 `scripts/prepare.sh` 钉住的版本现拉,本仓库只含移植层:

- `mobile/` — Go 壳包(`Start/Stop/WebLink`),在 magpie 源码树内编译
- `iosapp/` — SwiftUI 壳(XcodeGen 工程)+ 静音音频后台保活
- `.github/workflows/build-ios.yml` — macOS runner 出**未签名 ipa**(Actions artifact)

安装:用你现成 Apple ID 经 AltStore/Sideloadly/爱思助手签名侧载,7 天重签一次。

基于 upstream v0.1.4984。移植层与上游同样 MIT。
