# FontBox

![Build FontBox IPA](https://github.com/Lilith-0517/FontBox/actions/workflows/build.yml/badge.svg?branch=main)
![Latest Release](https://img.shields.io/github/v/release/Lilith-0517/FontBox?label=release&color=111111)
![Platform](https://img.shields.io/badge/iOS-26%20%2F%2027-111111)
![License](https://img.shields.io/badge/license-AGPL--3.0-111111)

专为 **iOS 27** 设计的全本地字体工坊与系统字体管理器（SwiftUI + 原生 Liquid Glass，零第三方 Swift 依赖）。  
从 **选 1 个源字体 → 一键生成四件套并入库 → 首页一键应用 → 清理缓存并重载界面**，全程在手机端离线完成。

> **测试设备**：`iPhone 17 Pro (iPhone18,1) / iOS 27 (24B156)`（`v1.3.0` 真机实测通过）  
> **最新安装包**：前往 [Releases](https://github.com/Lilith-0517/FontBox/releases/latest) 下载 `FontBox-v1.3.3.ipa`

---

## iOS 27 字体四件套路径

| 槽位 | 文件名 | 系统目标路径 |
|---|---|---|
| 中文全局 | `PingFangUI.ttc` | `/System/Library/PrivateFrameworks/FontServices.framework/CorePrivate/PingFangUI.ttc` |
| 英数全局 | `SFUI.ttf` | `/System/Library/Fonts/Core/SFUI.ttf` |
| 锁屏时间 | `ADTNumeric.ttc` | `/System/Library/Fonts/Core/ADTNumeric.ttc` |
| 状态栏电池 | `SFProRoundedStatusBar.ttf` | `/System/Library/PrivateFrameworks/UIKitCore.framework/SFProRoundedStatusBar.ttf` |

---

## 核心功能

### 1. 字体库（首页）
- **极简画廊风 + 原生 Liquid Glass**：单列「标题一行、内容满宽」、1px 横向分隔线、细圆环进度、细线滑点开关，自动适配浅色 / 深色模式。
- **方案管理**：支持导入 `.zip` 压缩包或多选 `.ttf` / `.ttc` / `.otf`，按文件名自动识别四件套槽位，支持实时搜索、重命名、单槽位增删替换。
- **直达操作**：每套字体方案直接提供 **「应用」** 与 **「详情」** 按钮；详情页包含锁屏 `09:41` / 电量 `88` / 中文 / 英数实时预览与自动体检报告。
- **主屏标签缓存清理**：清理前自动执行一次沙盒逃逸，删除 `/var/mobile/Library/Caches/MappedImageCache/` 下的 `com.apple.springboard-ContentCache_*`、`com.apple.springboard-LegibilityCache_*` 与 `PosterLegibilityKit-*` 并重启 `fontd` 系列服务；配合 **「重载界面」** 后主屏幕应用名即刻刷新为新字体。

### 2. 工坊（100% 本地离线）
内置整合 [huami1314/iFont](https://github.com/huami1314/iFont)（`ifont.sign.lc`，232 套变体模板）与 [ios27-font-guide](https://github.com/Lilith-0517/ios27-font-guide) 全部二进制字体工具，通过离屏 `WKWebView` 与分块传输运行，无需联网、无需上传文件：

- **一键四件套**：选 1 个或多个 `.ttf / .otf / .ttc` 源字体 → 自动串行执行 **iFont 转换 → PingFang 标点对齐/收紧与 UPM 缩放 → 生成真 TrueType `SFUI.ttf` → 自动读取本机备份换芯 `ADTNumeric.ttc` 与 `SFProRoundedStatusBar.ttf`** → 直接存入字体库新方案。
- **分步工具**（每步均支持 `ShareLink` 导出或存入字体库）：
  - **iFont 转换**：全局统配 / 粗细分离 / 三阶层次、`iOS 18–27` / `iOS 9–17` 兼容层、`TTC` / `TTF` 输出、命名模板及字重/字号/行距偏移。
  - **中文修复**：自动检测格式 / 子字体 / UPM / 标点，TrueType 自动勾选 `UPM 2048 → 1028`，支持标点对齐（大陆偏左下 / 居中）与宽度档位（原宽 / 适中 / 紧凑）。
  - **英数生成**：从 `.otf / .ttf` 抽取纯英数符号子集并转换为真 TrueType `SFUI.ttf`。
  - **锁屏 / 电池换芯**：自动优先使用 `Originals` 中已备份的苹果原版母版（也可手动选择）配合 `SFUI.ttf` 生成 `ADTNumeric.ttc` 与 `SFProRoundedStatusBar.ttf`。

### 3. 导入体检（`FontInspector.swift`）
自动解析 SFNT / TTC 头、`head.unitsPerEm`（检测 `UPM = 2048` 双倍字距问题）、`glyf` vs `CFF` 轮廓、`fvar` 可变轴、校验和 `0xB1B0AFBA` 及体积检查。

### 4. 目标与备份
- 覆写前自动备份系统原版至 `Documents/FontBox/Originals/`，支持单个或全部一键恢复。
- 支持 `ShareLink` 导出原版母版（例如 `ADTNumeric.ttc` / `SFProRoundedStatusBar.ttf`）。
- 支持添加受安全白名单校验的自定义 `/System/` 字体路径（自动拦截 Emoji / LastResort / 键盘关键字体）。

---

## 快速上手（真机）

1. **首次使用**：打开 App → 点 **「初始化」**（首次需联网拉取签名 offsets profile，执行 exploit 期间请勿切后台）。
2. **备份原版母版**（推荐在重启后、尚未修改字体时执行一次）：切到 **「目标」** 页备份四件套，尤其是锁屏 `ADTNumeric.ttc` 和电池 `SFProRoundedStatusBar.ttf`，后续「工坊 → 一键四件套」会自动复用。
3. **做一套字体**：下载任意开源 `.ttf / .otf`（推荐 `UPM = 1000`、简繁日覆盖全的字体，如小赖字体、源泉圆体、漓雨手书）→ 切到 **「工坊 → 一键四件套」** 选中源字体并生成入库。
4. **应用并生效**：回 **「字体库」** 点方案右下角 **「应用」**（默认自动清理主屏标签缓存）→ 点 **「重载界面」** 注销 SpringBoard 即可生效。
5. **重启后**：系统字体会还原为原版，重新打开 App 点一次「初始化 → 应用 → 重载界面」即可。

---

## 推荐测试开源字体

以下字体均为单文件直链、简繁日字库齐全且 `UPM = 1000`：
- **小赖字体（偏可爱手写风）**：[`Xiaolai-Regular.ttf`](https://github.com/lxgw/kose-font/releases/download/v3.126/Xiaolai-Regular.ttf)
- **漓雨手书（行楷/手写风）**：[`LiyuShoushu.ttf`](https://github.com/InkPantherType/LiyuShoushu/releases/download/v0.107/LiyuShoushu.ttf)
- 更多选型与避坑细节见 [ios27-font-guide](https://github.com/Lilith-0517/ios27-font-guide)。

---

## 后端与架构

- **`FontBox/Core/LaraFontBackend.swift`**：基于 vendored [Eld3rly/lara-f2](https://github.com/Eld3rly/lara-f2) `v2.0.4-build124`（`Vendor/lara-core/`，含 MTE 延后卸载保护与 42-bit aperture 修复，出处见 `Vendor/lara-core/NOTICE.md`）。字体覆写走 VFS 路径；仅在清理主屏标签缓存时懒执行一次沙盒逃逸；退后台 / 注销前自动挂起 carrier、回前台恢复。
- **`FontBox/Core/FontToolBridge.swift` + `FontBox/Resources/FontTools/`**：离屏 `WKWebView` 分块 I/O 桥接，离线运行 `ifont-templates.js` / `ifont-engine.js` 与 `ios27-font-guide` 工具集（总体积约 600 KB）。
- **`FontBox/Views/`**：`MinimalTheme.swift`（极简设计令牌与 `ClockGlyphPreview`）、`RootView.swift`、`LibraryView.swift`、`WorkshopView.swift`、`PackDetailView.swift`、`TargetsView.swift`、`LogConsoleView.swift`。

---

## 版本记录

- **`V1.3.3 (build 8)`** — 修复 `UPM = 512` 等小网格中文字体未自动缩放到 `1028` 导致汉字半宽挤压重叠的问题：自动缩放条件改为 `abs(upm - 1028) > 60`（双向支持放大/缩小）；`pingfang.js` 新增复合字形缩放支持；`FontInspector.swift` 补充 `UPM < 800` 告警。
- **`V1.3.2 (build 7)`** — `ADTNumeric.ttc` 与 `SFProRoundedStatusBar.ttf` 换芯新增超体积自动轮廓精简（`simplifySimpleGlyph`），当高细节仿宋/手写字体超出苹果原版字节上限时自动逐级精简直至 `<= 原版字节数` 以通过 VFS 覆写校验。
- **`V1.3.1 (build 6)`** — 将 `SFUI.ttf` 抽轮廓改为原生 CoreText（仅读取约 220 个英数符号），解决 39 MB+ 大体积中文字体在 `WKWebView` 内因 `opentype.js` 整库解包引发的内存异常；同步为 `bridge.html` 补齐 `try/catch` 真实 JS 异常与调用栈透传，并将输入缓冲改为同步释放。
- **`V1.3.0 (build 5)`** — 新增离线 **「工坊」** Tab（完整整合 `iFont` 与 `ios27-font-guide`）；修复左上角标题圆形玻璃裁切、右上角双层嵌套玻璃、详情页 `09:41` 数字重叠及底栏图标显示为「格式」文字的问题。已真机验证通过。
- **`V1.2.0 (build 4)`** — 极简主义画廊风 UI 重构 + 原生 iOS 26/27 Liquid Glass；首页方案卡片收紧间距并新增直达「应用」按钮；发布 IPA 命名统一带上版本号（`FontBox-vX.Y.Z.ipa`）。
- **`V1.1.1 (build 3)`** — 清理主屏标签缓存前先执行 `sbx_escape` 逃逸沙盒，补充逐项删除日志与显式报错（[#2](https://github.com/Lilith-0517/FontBox/issues/2)）。
- **`V1.1.0 (build 2)`** — 首个接入真实 VFS 写入后端的版本（[#1](https://github.com/Lilith-0517/FontBox/issues/1)）。

---

## 构建

```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
```

脚本会解码仓库内的 base64 二进制资源（`.hwx` 模板、`libxpf.dylib`、`AppIcon`）、重新生成 `FontBox.xcodeproj`、以 `arm64e` 编译归档并注入 `Config/FontBox.entitlements`（需 `ldid`，若本机无 `ldid` / `brew` 也可用系统自带 `codesign --force --sign - --entitlements Config/FontBox.entitlements` 替代）。部署目标为 iOS 26.0，需 Xcode 26/27 SDK。

---

## 致谢与协议

- 底层 VFS 写入核心：[Eld3rly/lara-f2](https://github.com/Eld3rly/lara-f2)
- 字体转换引擎：[huami1314/iFont](https://github.com/huami1314/iFont)（`ifont.sign.lc`）
- iOS 27 四件套工具与指南：[Lilith-0517/ios27-font-guide](https://github.com/Lilith-0517/ios27-font-guide)
- 本项目按 **AGPL-3.0** 协议开源（见 `LICENSE`）。
- 维护：Lilith · 协助开发：Gemini
