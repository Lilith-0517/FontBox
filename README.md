# FontBox

![Build FontBox IPA](https://github.com/Lilith-0517/FontBox/actions/workflows/build.yml/badge.svg?branch=main)

纯 SwiftUI 编写的 iOS 27 字体库管理、体检、预览与打包框架（零第三方依赖），围绕 iOS 27 字体四件套设计：

- **中文全局**：`/System/Library/PrivateFrameworks/FontServices.framework/CorePrivate/PingFangUI.ttc`
- **英数全局**：`/System/Library/Fonts/Core/SFUI.ttf`
- **锁屏时间**：`/System/Library/Fonts/Core/ADTNumeric.ttc`
- **状态栏电池**：`/System/Library/PrivateFrameworks/UIKitCore.framework/SFProRoundedStatusBar.ttf`

## 功能一览
1. **多套字体方案管理**：支持直接导入 `.zip` 压缩包或多选 `.ttf` / `.ttc` / `.otf`，按文件名自动匹配四件套槽位，支持方案重命名、增删替换单槽位、一键收藏切换。
2. **实时 CoreText 预览**：中文正文 + 英数 + 锁屏时钟 `09:41` + 电池电量 `88` 实时渲染预览。
3. **导入自动体检（`FontInspector.swift`）**：
   - 自动解析 SFNT / TTC 头、`head.unitsPerEm`（检测 `PingFangUI.ttc` 的 `UPM = 2048` 双倍字距坑）、`glyf` vs `CFF` 轮廓校验、`fvar` 可变轴检查、整文件校验和 `0xB1B0AFBA` 以及体积不超过系统原版上限校验。
4. **原版备份、母版导出与自定义路径**：
   - 覆写前自动备份系统原版至 `Documents/FontBox/Originals/`，支持一键恢复全部或单个原版、支持 `ShareLink` 导出原版母版（如 `SFProRoundedStatusBar.ttf`），并支持添加其他受安全白名单校验的系统字体路径（自动拦截 Emoji / LastResort / 键盘关键字体）。

## 版本
**V1.3.0 (build 5)** — 新增离线「工坊」Tab，内置整合 [huami1314/iFont](https://github.com/huami1314/iFont)（`ifont.sign.lc`，232 套变体模板）与 [ios27-font-guide](https://github.com/Lilith-0517/ios27-font-guide) 四件套工具（一键四件套全自动管线 + `iFont` / `PingFang` / `SFUI` / `ADTNumeric` / `SFProRoundedStatusBar` 分步工具，成品可直接存入字体库或导出）；同步修复真机反馈的左上角标题圆形玻璃裁切、右上角双层嵌套玻璃、详情页 `09:41` 数字重叠与底栏图标显示为「格式」文字的问题。

**V1.2.0 (build 4)** — 界面全面改版为极简主义画廊风（单列标题一行+满宽内容、左竖线无框方案卡片、细圆环进度、细线滑点开关、原生 iOS 26/27 Liquid Glass 按钮/底栏/提示条）；首页字体方案收紧间距、移除冗余行并新增直达「应用」与「详情」按钮；发布 IPA 文件名带上版本号（`FontBox-v1.2.0.ipa`）。

**V1.1.1 (build 3)** — 修复主屏应用名旧字体缓存清不掉（issue #2）：清缓存前先跑一次沙盒逃逸再删 MappedImageCache 三类标签缓存目录，逐项打日志、失败明确报错，不再静默报完成。

**V1.1.0 (build 2)** — 首个带真实写入后端的版本。

## 后端
`FontBox/Core/LaraFontBackend.swift` 实现 `FontBackendProtocol` 6 个方法，底层是
vendored 的 [Eld3rly/lara-f2](https://github.com/Eld3rly/lara-f2) `v2.0.4-build124`
核心（`Vendor/lara-core/`，含 MTE 延后卸载保护与 42-bit aperture 修复，出处见
`Vendor/lara-core/NOTICE.md`）。字体覆写走 VFS 路径（exploit + `vfs_init` +
`vfs_overwritefile`）；清主屏标签缓存时才懒跑一次沙盒逃逸（缓存目录在沙盒外、VFS 无 unlink）；初始化先拉取签名 offsets profile（首次需联网）。
退后台/注销前自动挂起 carrier、回前台恢复，避免 panic。整个 App 按 AGPL-3.0 发布
（见 `LICENSE`）。

## 真机使用要点
1. 首次打开点「初始化后端」（需联网拉 profile，跑 exploit 期间别切后台）。
2. 导入字体包后一键应用：四件套依次覆写，覆写前自动备份原版，任一槽位失败整体回滚。
   首次备份请在重启后、没用其他工具改过字体时做，备到的才是真原版。
3. 应用后点注销（respring）生效。
4. 重启手机后字体恢复原版，需要重新初始化后端再应用一次。

## 构建命令
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
```
脚本会先把仓库里 base64 存的二进制（`.hwx` 模板、`libxpf.dylib`、AppIcon）解码、
重新生成工程，再以 arm64e 打包并用 ldid 注入 entitlements。产物位于
`build/FontBox.ipa`。CI 使用 macos-26 runner（部署目标 26.0 需要 Xcode 26 SDK），排队可能较久。
