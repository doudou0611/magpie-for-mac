# Magpie 的 macOS 前端

在仓库根目录运行。构建需要 macOS、带有 macOS 26 或更高 SDK 的 Xcode、Python 3 和符合根目录 `go.mod` 的 Go 工具链。脚本默认使用本机架构，如果已有 `dist/go/bin/go`，会先用它。

```sh
native/macos/build.sh
codesign --verify --deep --strict dist/magpie.app
```

产物是启用强化运行时的本机临时签名版 `dist/magpie.app`，没有公证。脚本只构建，不安装或启动。应用使用原 Magpie 的标识、配置目录和单实例交接。在已有 Magpie 的机器上直接运行会使用现有数据。常规的 `make app` 继续构建上游版本。

macOS 26 及以上默认启用 SwiftUI Liquid Glass。在「设置 → 常规」页标题旁可切换磨砂和液态玻璃，同一台 Mac 上的主窗口与菜单栏面板共享这个外观偏好。部署目标是 macOS 12，旧系统使用磨砂。系统开启「减少透明度」时改用实色。

## 实现边界

- Go 和 Wails 仍然拥有应用生命周期、原窗口、API、托盘及 Dock。构建脚本将 SwiftUI 和一个 Objective-C 启动入口链接进同一可执行文件。Swift 对象文件名含内容摘要，避免只改前端时复用旧的 Go 链接缓存。
- SwiftUI 负责主窗口及面板的导航、标题栏操作、材质、通用开关和分段按钮、用量汇总和概览柱状图。原页面继续驱动插件、自定义编辑器、终端、图表交互、数据筛选和弹窗。这是混合前端，保留了 WebKit 依赖。
- `bridge.js` 仅在桌面本地根页面的隔离脚本环境里工作。它读取可见标题、控件状态、位置、已格式化的统计值和柱高。原页面继续计算价格、Token、缓存和时段，Swift 不直接访问凭据、请求正文或 Go API。切换页面、键盘聚焦、滚动和弹窗时由原控件接管相应操作。
- `Bird.swift` 使用从原始 `index.html` 提取的整鸟和三个 SVG 蒙版。起始延迟、旋转轴、关键帧和缓动与 `app.css` 对应。列表和插件说明页中的喜鹊沿用原加载逻辑。路由飞行、资源库标识和脱敏图继续使用原页面共享的 SVG 定义。
- WebKit 的透明底色使用与上游 `glide_darwin.go` 相同的受保护 KVC 调用。若系统不支持该开关，保留原页面底色和内嵌控件。浏览器和其他平台不加载这个前端。
- 设置页的卡片边框、控件和内容始终在同一 WebKit 滚动层绘制。固定的侧栏和工具栏保留 SwiftUI 系统材质。不要在滚动期间用异步回传的坐标绘制第二层玻璃边框。

## 从自己的 GitHub 仓库更新

此构建只从 [doudou0611/magpie-for-mac 的 Releases](https://github.com/doudou0611/magpie-for-mac/releases) 获取版本、说明、校验文件和安装包。设置 → 关于 → 更新源可打开发布页。检查频率、自动下载、重启和镜像设置仍然生效。没有发布时会提示未找到版本。合并上游代码或只打标签不会更新已安装的应用。

1. 首次使用前，将 `native/macos/` 和 `.github/workflows/macos-release.yml` 一同提交至 fork 的 `main`，在仓库启用 Actions。只在可信仓库使用此流程，发布前请审阅从上游合并的代码和工作流。
2. 在仓库 Settings → Environments 创建 `macos-release`，限制只有 `main` 分支可以使用。添加名为 `MAGPIE_MAC_ED25519_PEM` 的环境机密，内容使用本机 `~/Library/Application Support/Magpie UI Signing/release.pem` 的完整 PEM。妥善离线备份该文件，不要提交至 Git，不要附在 Release 中。代码只保存对应的公钥 `release/ed25519.pub`。更换密钥后，旧客户端无法验证新版本。
3. 版本号跟随上游 `yetone/magpie` 的 `main`：取本次合并进来的最新上游发布的版本（例如 `0.1.6960`），`nightly-upstream-sync` 会自己取好并触发构建。手动补发时在 Actions → Magpie for Mac → Run workflow 选择 `main`，填写上游 `main` 已发布、本仓库尚未发布过的版本号（不带 `v`）；不再使用自增的独立版本号。工作流构建 Apple 芯片版，验证签名，生成 GitHub 构建证明，发布 ZIP、`SHA256SUMS` 和 `SHA256SUMS.sig`。上游的 Release 工作流不用于此版本。
4. 如 macOS 26 构建机长时间排队，可以取消仍在排队的任务，勾选 `use_macos_15` 重新运行。备用构建机使用 Xcode 26.3，仍为 Apple 芯片版。
5. 在应用里检查更新，或用 `magpie update check` 只检查版本。尝鲜版跟随最新正式 Release。每日版和稳定版按 `channels` 分支选择，首次以第一个版本初始化。每日版每天 UTC 03:17 更新，稳定版每周一选择发布至少三天的版本。没有独立的紧急发布通道。

构建时 `release/configure.py` 在 `dist/mac-ui/update` 生成 Go 的 `-overlay` 文件，仅对本次构建替换更新来源、发布公钥、证明对应的仓库与工作流及界面提示。不会写入上游源文件或改动用户保存的更新偏好。源码结构变化导致匹配失败时，应核对上游更新器后再构建。不要把 `MAGPIE_UPDATE_FEED` 设为 GitHub 地址，该变量是上游测试开关，会改变校验要求。

本机可验证发布流程，需要 OpenSSL 3 或更高版本。下面的命令不会访问真实账号或发布到 GitHub。

```sh
export MAGPIE_MAC_VERSION=0.1.6960
native/macos/build.sh
native/macos/release/package.sh
native/macos/release/check.sh
```

签名测试使用实际 ZIP 和应用内的公钥，另用本地模拟服务器验证各渠道、更新说明、错误签名、缺失证明和上游身份拒绝。只有工作流发布后才能验证真实 GitHub 构建证明及在线升级。临时签名和原作者的 Developer ID 不同，首次切换可能需要重新允许 macOS 权限。

### 两个 Mac 队列都繁忙时

可在可信 Apple 芯片 Mac 上的干净 `main` 检出中运行以下命令。仅适用于尚无对应 tag 的版本。签名绑定 Git 提交、版本和输入文件摘要，提交变动后必须重新准备。GitHub Actions 在 Linux 上验证输入签名、生成分发 ZIP、签署校验清单并对最终 ZIP 出具证明。此模式的编译与应用代码签名均在本机完成。

```sh
export MAGPIE_MAC_VERSION=0.1.6960
native/macos/release/candidate.sh prepare
gh release create "v$MAGPIE_MAC_VERSION" --draft --target "$(git rev-parse HEAD)" \
    --title "Magpie for Mac $MAGPIE_MAC_VERSION" --notes-file "native/macos/release/notes/$MAGPIE_MAC_VERSION.md" \
    dist/candidate/candidate.zip dist/candidate/candidate.sig
gh workflow run macos-release.yml --ref main -f version="$MAGPIE_MAC_VERSION" -f signed_candidate=true
```

不要手动发布草稿。工作流会移除输入文件，发布最终 ZIP、校验清单与签名。

## 离线验收

```sh
native/macos/build.sh test
MAGPIE_UI_PREVIEW=1 native/macos/build.sh test
```

在已登录图形桌面的 Mac 上运行。测试用专属窗口、非持久 WebKit 存储、临时外观偏好和虚构的本地 API 回应。第二条命令另存测试窗口截图到 `dist/mac-ui/`，需要系统允许窗口捕获。测试覆盖主导航、分组折叠、确认框、深浅模式、用量周期和子页、语言、面板、喜鹊分层与加载等。它无法替代真实账户、插件或长会话的端到端验收。

合并上游更新后，重点检查 `#nav`、`.nav-sub`、`#stats`、`#chart`、`#ledKpi`、`#panelUsage` 的结构和原喜鹊的动画定义。选择器或控件顺序有变化时，应同步修改前端适配和测试。
