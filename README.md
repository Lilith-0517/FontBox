# FontBox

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

## 构建命令
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
```
产物位于 `build/FontBox.ipa`（默认使用 `PreviewOnlyFontBackend` 只读预览模式，可直接打开检查 UI、导入字体包、实时预览与体检）。

## 在 Xcode 中接入你的写入后端
打开 `FontBox.xcodeproj`，实现 `FontBox/Core/FontBackend.swift` 中的 `FontBackendProtocol`（共 6 个方法：`initialize`、`readSystemFile`、`systemFileSize`、`overwriteSystemFile`、`clearFontCaches`、`requestUIReload`），然后在 `FontBox/FontBoxApp.swift` 的 `init()` 中替换为你的实现即可，无需改动任何界面与业务逻辑代码。
