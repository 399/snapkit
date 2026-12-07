# SnapKit 技术参考规范

本文件是项目的“能力 → 参考实现”索引。后续每加一个功能，先在 §2 找到对应行，
再去表里给出的具体文件看实现，最后把取舍写进 `docs/DECISIONS.md`。

> 原则：**只读参考，不复制 GPL 代码。** 本项目为 MIT。参考 MIT/BSD 项目时也建议
> 重写而不是整段搬运，保证风格统一、责任边界清楚。

## 1. 许可矩阵（2026-12-01 核对）

| 项目 | 许可 | 能否复用代码 | 说明 |
|---|---|---|---|
| [capcap](https://github.com/realskyrin/capcap) | MIT | ✅ | 首选参考；SwiftPM + AppKit，macOS 14+ |
| [Capso](https://github.com/lzhgus/Capso) | MIT | ✅ | 模块划分最清晰；Swift 6 + SwiftUI，macOS 15+ |
| [Snapzy](https://github.com/duongductrong/Snapzy) | BSD-3-Clause | ✅（保留版权声明） | 功能最全的 SwiftUI 实现；Xcode 工程 |
| [ScrollSnap](https://github.com/Brkgng/ScrollSnap) | MIT | ✅ | 滚动截图拼接算法 |
| [macshot](https://github.com/sw33tLie/macshot) | GPL-3.0 | ❌ 仅看思路 | 功能最全，但 GPL 会传染 |
| [snow-shot](https://github.com/mg-chao/snow-shot) | GPL-3.0 | ❌ 仅看思路 | C++/Qt，Windows 为主 |
| [flameshot](https://github.com/flameshot-org/flameshot) | GPL-3.0 | ❌ 仅看思路 | Qt，macOS 体验差 |
| Apple 文档 / Sample Code | Apple 许可 | ✅ | API 用法以官方为准 |

## 2. 能力索引

| 能力 | 本项目位置 | 参考实现（仓库:路径） | 关键点 |
|---|---|---|---|
| 显示器采集 | `SnapKit/Capture/ScreenCapturer.swift` | capcap `capcap/Capture/ScreenCapturer.swift`；Capso `Packages/CaptureKit/Sources/CaptureKit/`；Snapzy `Snapzy/Services/Capture/` | `SCScreenshotManager.captureImage` + `SCContentFilter(display:excludingWindows:)`；宽高取 `CGDisplayPixelsWide/High`，不要用 point 尺寸 |
| Retina 裁剪与坐标 | `ScreenCapturer.crop` | capcap `Tests/capcapTests/ScreenCapturerDimensionTests.swift` | 用 `image.width / screen.frame.width` 反推缩放，避免硬编码 2x；y 轴要翻转 |
| 区域选区遮罩 | `SnapKit/Selection/SelectionView.swift`、`SelectionSession.activate` | capcap `capcap/Capture/SelectionView.swift`、`OverlayWindowController.swift`；Capso `App/Sources/Capture/CaptureOverlayView.swift`；macshot `macshot/UI/Overlay/SelectionBorderOverlay.swift` | 每个 `NSScreen` 一个 borderless 窗口，层级 `.screenSaver`；even-odd 路径挖洞；Esc 取消；选区显示像素尺寸；只有指针所在屏是 active 并显示提示/HUD；非 key 窗口 `acceptsFirstMouse` 返回 true，首次点击直接落入选区 |
| 遮罩冻结首帧 | `CaptureCoordinator` + `SelectionSession.begin(images:)` | macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift` 的冻结截图思路 | 先截所有屏，再把图交给遮罩；取色、裁剪都用同一张冻结图，避免遮罩被截进去 |
| 取色 HUD | `SnapKit/Selection/ColorSampler.swift`、`SelectionView.drawColorHUD` | Snapzy 取色交互；Apple `CGImage` 像素读取 | 从冻结 `CGImage` 按视图/图像比例取像素；默认 HEX，按一下 Shift 切换 RGB/HEX 并保持，按 `C` 写 `NSPasteboard` 并直接取消选区；HUD 贴边时翻转/夹取 |
| 区域模式窗口吸附 | `SelectionView.updatePointer` + `WindowHitTester` | macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift`；capcap `WindowDetector.swift` | 鼠标未按下时只更新 hover 高亮；单击且未拖拽就截窗口，拖拽超过 3pt 切自由选区 |
| 窗口命中 | `SnapKit/Capture/WindowHitTester.swift` | capcap `capcap/Capture/WindowDetector.swift`；macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift` | `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements])`；只要 `layer == 0`；CG 全局坐标原点在主屏左上，需 `y = H - cgY - h` 转 AppKit |
| 窗口采集 | `ScreenCapturer.captureWindow` | capcap `capcap/Capture/WindowCaptureSource.swift`、`WindowCapturePreparation.swift`；Capso `CaptureCoordinator.swift` | `SCContentFilter(desktopIndependentWindow:)`；宽高 = 窗口 point 尺寸 × 所在屏 scale |
| 全屏采集 | `CaptureCoordinator.captureFullScreen` | Capso `App/Sources/Capture/CaptureCoordinator.swift` | 取鼠标所在屏；`showsCursor = false` |
| 快速截图 | `CaptureCoordinator.deliverCapture`、`Prefs.fastCapture` | 自有实现 | 菜单栏或设置开启后，区域/窗口/全屏截图直接 `ImageExporter.copyToPasteboard`，不创建 `InlineEditorController` 浮层；菜单勾选与设置勾选双向同步 |
| 全局快捷键 | `SnapKit/Support/HotKeyCenter.swift` | capcap `capcap/Trigger/HotkeyManager.swift`；macshot `macshot/Services/HotkeyManager.swift` | Carbon `RegisterEventHotKey`：**不需要辅助功能权限**；不要用 `CGEventTap`（要权限） |
| 快捷键录制 | `SnapKit/Settings/HotKeyRecorderView.swift` | Capso `App/Sources/Preferences/Tabs/ShortcutSettingsView.swift`；capcap `capcap/Trigger/KeyMonitor.swift` | `NSEvent.keyCode` 与 Carbon 修饰键一一对应；不强制含 ⌘/⌥/⌃，支持单键与任意修饰键组合；冲突时 `RegisterEventHotKey` 返回非 0 |
| 快捷键冲突检测 | `Support/InputPermission.swift`、`Support/HotKeyConflictMonitor.swift` | capcap `capcap/Trigger/KeyMonitor.swift`；Apple `CGPreflightListenEventAccess` | 先用 `CGPreflightListenEventAccess` 检查输入监控；全局 `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)` 只观察不拦截；按下后 0.45s 内 Carbon 没触发就标记“按下无响应” |
| 原位标注浮层 | `SnapKit/Editor/InlineCanvasView.swift`、`InlineEditorController.swift` | macshot `macshot/UI/Overlay/` 系列；Capso `App/Sources/AnnotationEditor/` | 无标题栏窗口铺满截图所在屏；截图按截取时的全局 rect 绘制；不压暗屏幕，截图边缘用 CGContext 阴影；默认“鼠标”工具可拖动截图，未选中标注时滚轮围绕指针缩放；选中标注时滚轮调线宽；缩放百分比锚定截图左上角并随截图移动；保存/复制只合成原图+标注 |
| 底部浮动工具条 | `InlineEditorController.buildToolbar` | macshot `EditorTopBarView.swift`；Snapzy 工具栏 | 工具按钮 + OCR + 颜色 + 粗细 + 撤销/重做 + 保存/复制/取消；工具条优先放截图下方，空间不足翻到上方，再不足放进截图内部；默认隐藏，鼠标进入截图或工具条区域才显示；`InlineCanvasView.scrollWheel` 普通滚动缩放截图并在左上角显示比例，缩放时跳过阴影/降低采样，⌥+滚动调粗细并同步滑杆 |
| 标注二次编辑 | `SnapKit/Editor/InlineCanvasView.swift`、`InlineEditorController.swift` | capcap `capcap/Editor/Annotations.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationObject.swift` | 绘制提交后自动选中；当前工具类型命中已有形状即选中；矩形/椭圆/铅笔/马克笔/马赛克显示 8 个控制点，文字显示 4 角 + 上方旋转圆点，线条/箭头只显示两端点；`Del` 删除、`⌃⇧C`/`⌃⇧V` 内部复制/粘贴、按住 `⌃` 拖拽克隆；颜色/线宽应用到选中形状；`Tab` 切换线/箭头 |
| 标注数据模型 | `SnapKit/Editor/Annotation.swift` | capcap `capcap/Editor/Annotations.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationObject.swift`；macshot `macshot/Model/Annotation.swift` | 坐标存**图像像素坐标、原点左下**，与视图尺寸解耦；渲染/导出共用同一套坐标 |
| 标注渲染 | `SnapKit/Editor/AnnotationRenderer.swift` | capcap `capcap/Editor/EditCanvasView.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationRenderer.swift` | 直接 `CGContext` 画；文字用 `CTLineDraw`；线宽按导出倍率缩放 |
| 马赛克 | `AnnotationRenderer.drawMosaic` | capcap `capcap/Editor/MosaicTool.swift` | 局部降采样再放大，`interpolationQuality = .none`；`CGImage.cropping` 是左上原点，注意翻转 |
| 文字标注 | `InlineEditorController.commitText`、`AnnotationRenderer.drawText` | capcap `Tests/capcapTests/TextAnnotationCalloutLeaderTests.swift`；Capso `App/Sources/AnnotationEditor/AnnotationTextEditor.swift` | `NSTextField` 覆盖在画布上，回车提交；字号随图像高度取比例；文字支持 `rotation`、四角缩放字号、上方圆点旋转；Shift + 四角恢复水平并保持字号 |
| 撤销 / 重做 | `EditorWindowController` | capcap `capcap/Editor/EditorShortcutRegistry.swift` | 快照数组最省事；提交前 push，重做栈在新增时清空 |
| 编辑器窗口 / 工具栏 | `EditorWindowController`、`EditorToolbarView` | macshot `macshot/UI/Editor/EditorView.swift`、`EditorTopBarView.swift`；Capso `App/Sources/AnnotationEditor/AnnotationToolbar.swift` | 顶部工具栏 + 自适应画布；窗口尺寸按图片比例算，别超过屏幕 |
| 复制 / 保存 | `SnapKit/Editor/ImageExporter.swift` | Capso `App/Sources/Editor/EditorOutputFormat.swift`；capcap `capcap/Capture/ClipboardManager.swift` | 粘贴板同时写 PNG 和 TIFF；保存用 `NSSavePanel` |
| 菜单栏 | `SnapKit/App/AppDelegate.swift` | capcap `capcap/UI/StatusBarController.swift`；Snapzy `Snapzy/App/AppStatusBarController.swift` | `NSStatusItem` + `LSUIElement = true`；不显示 Dock 图标 |
| 权限引导 | `SnapKit/Support/Permissions.swift`、`InputPermission.swift` | capcap `ThirdParty/PermissionFlow/`；Capso `Packages/SharedKit/Sources/SharedKit/Permissions/PermissionManager.swift` | 屏幕录制用 `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`；输入监控用 `CGPreflightListenEventAccess` / `CGRequestListenEventAccess`；授权后通常要重启应用 |
| 设置窗口 | `Settings/SettingsWindowController.swift` | capcap `capcap/Settings/`；Capso `App/Sources/Preferences/` | 快捷键行 + 选项行 + 权限状态 |
| 长截图（后续） | 未实现 | ScrollSnap 全仓库；capcap `capcap/Capture/ScrollCapturer.swift`、`ScrollFrameMatcher.swift`；macshot `macshot/Capture/ScrollStitcher.swift` | 固定列/行做重叠匹配；滚动时保留上一帧，匹配失败要能回退 |
| 取消与自动收起 | `SelectionView`、`SelectionSession`、`InlineEditorController` | `Prefs.cancelOnAppSwitch` + `NSWorkspace.didActivateApplicationNotification`；`rightMouseDown`；本地 key monitor | Esc、工具栏关闭按钮、非编辑右键、其他应用激活；应用激活自动取消可在设置“行为”关闭 |
| 剪贴板钉图 | `SnapKit/Capture/ClipboardPin.swift`、`CaptureCoordinator.pinClipboard` | Capso `App/Sources/AnnotationEditor/`；macshot `macshot/UI/Overlay/` | `NSPasteboard.general` 读 PNG/TIFF/NSImage；纯文本用 `NSGraphicsContext` 白底 2x 渲染成图片；复用原位编辑浮层，钉在指针附近；不需要屏幕录制权限 |
| OCR | `SnapKit/Editor/TextRecognizer.swift`、`InlineEditorController.recognizeText`、`CaptureCoordinator.presentOCR` | Capso `Packages/OCRKit/`；macshot `macshot/Services/VisionOCR.swift`；Snapzy `Snapzy/Services/Media/OCR/` | 本机 Vision：`VNRecognizeTextRequest`，`recognitionLevel = .accurate`，语言 `zh-Hans`/`en-US`，`usesLanguageCorrection = true`；完全离线、无第三方依赖；按 boundingBox 聚合成行后复制纯文本，不做选择/二次编辑；`⌃⌥O` 快速 OCR 选区不压暗、窗口/选区浅灰，单击窗口/回车或拖拽选区后由 `OCRResultHUD` 浮窗提示并复制 |
| 钉图 | `InlineEditorController` / `InlineCanvasView`、`CaptureCoordinator.pinClipboard` | Capso `App/Sources/Capture/PinnedScreenshotController.swift`；capcap `capcap/Capture/PinLauncher.swift` | 原位编辑器已支持置顶、拖动和滚轮缩放；剪贴板图片/文字入口 `⌃⌥P` 已接入，复用同一浮层 |
| 美化（后续） | 未实现 | capcap `capcap/Editor/BeautifyRenderer.swift`；Capso `BeautifyRenderer.swift` | 背景渐变/壁纸 + 圆角 + 阴影 + 内边距 |
| 录屏（后续） | 未实现 | Capso `Packages/RecordingKit/`；Snapzy `Snapzy/Services/Recording/`；macshot `macshot/Capture/RecordingEngine` 相关 | `SCStream` + `AVAssetWriter`；音视频分轨再合并 |
| 历史记录（后续） | 未实现 | capcap `capcap/Capture/HistoryManager.swift`；Capso `App/Sources/History/` | 本地目录 + 索引，别把图塞 UserDefaults |

## 3. 四个主力参考项目速览

### capcap（MIT，首选）
- 结构：`capcap/Capture`（采集、遮罩、长截图）、`capcap/Editor`（标注、美化、马赛克）、
  `capcap/Trigger`（Carbon 热键）、`capcap/UI`（状态栏）。
- 强项：对象化标注（画完还能改）、双击 ⌘ 触发、窗口贴边、SwiftPM 打包 `.app`。
- 注意：代码量约 3.3 MB / 210 个 Swift 文件，直接 fork 会背上它的历史包袱。

### Capso（MIT，工程分层最好）
- 结构：`App/Sources/Capture|AnnotationEditor|Preferences`，能力拆到 `Packages/CaptureKit`、
  `AnnotationKit`、`OCRKit`、`RecordingKit`。
- 强项：CleanShot 风格 HUD、选区比例预设、模块边界清楚，适合抄“怎么分层”。
- 注意：Swift 6 + macOS 15+，XcodeGen 工程；本机只有 CLT 时编不了。

### Snapzy（BSD-3，功能最全的 SwiftUI 实现）
- 结构：`Snapzy/Services/Capture`、`Snapzy/Features/Annotate`、`Snapzy/Services/Media`。
- 强项：滚动截图、OCR、标尺、取色、录屏、CLI/Raycast 集成。
- 注意：1200+ Swift 文件、Xcode 工程；适合查“某个边缘情况怎么处理”。

### macshot（GPL-3，只读）
- 强项：19+ 标注工具、滚动拼接、PII 自动打码、录屏编辑器，交互细节最全。
- 注意：**不能复制任何代码**；它的 `ScrollStitcher`、`WindowSnapping` 可以看思路。

## 4. 本项目实现约定

1. **坐标**：`CGImage` 像素为准。标注存图像坐标、原点左下；视图 point 与像素之间一律用
   `image.size / screen.frame.size` 计算，禁止硬编码 `2.0`。
2. **多屏**：每个 `NSScreen` 一个遮罩窗口；CG 全局坐标原点在主屏左上，AppKit 全局原点在
   主屏左下，转换公式 `appKitY = mainScreenHeight - cgY - height`。
3. **截屏时机**：先关闭遮罩，延迟 ~120 ms 再采集，否则会把遮罩截进图里。后续如需更快，
   可在 `SCContentFilter` 里排除本进程窗口。
4. **权限**：TCC 按 bundle id + 签名记录。项目已配置本地自签名证书
   `SnapKit Local Signing`（`scripts/build-app.sh` 自动使用），指定要求是
   `identifier + certificate leaf`，重编译不会掉权限。ad-hoc 签名的要求是 cdhash，
   每次编译都变，只能临时用。换证书/换机器要重新授权；正式分发换 Developer ID 并公证。
5. **线程**：采集是 async，UI 统一 `@MainActor`；Carbon 热键回调已在主线程。
6. **依赖**：不引入第三方库；系统框架够用（AppKit、ScreenCaptureKit、Carbon、CoreText、Vision）。

## 5. 关键 API 速查

- 采集：`SCShareableContent.excludingDesktopWindows(_:onScreenWindowsOnly:)`、
  `SCContentFilter(display:excludingWindows:)`、`SCContentFilter(desktopIndependentWindow:)`、
  `SCStreamConfiguration`、`SCScreenshotManager.captureImage(contentFilter:configuration:)`
- 窗口枚举：`CGWindowListCopyWindowInfo(_:_:)`，字段 `kCGWindowNumber`、`kCGWindowLayer`、
  `kCGWindowBounds`、`kCGWindowOwnerPID`
- 热键：Carbon `RegisterEventHotKey` / `UnregisterEventHotKey` / `InstallEventHandler`
- 权限：`CGPreflightScreenCaptureAccess()`、`CGRequestScreenCaptureAccess()`、
  `CGPreflightListenEventAccess()`、`CGRequestListenEventAccess()`、`AXIsProcessTrusted()`
- 全局按键旁路监听：`NSEvent.addGlobalMonitorForEvents(matching: .keyDown)`（需要输入监控）
- 剪贴板：`NSPasteboard.general.setData(_:forType: .png)`
- 本地 OCR：`VNRecognizeTextRequest` / `VNImageRequestHandler(cgImage:)`（Vision，完全离线）

## 6. 更新规则

- 新增能力：先在 §2 加一行（本项目位置 + 参考路径 + 关键点），再写代码。
- 参考 GPL 项目：只记录“思路/交互”，不贴代码片段。
- 参考 MIT/BSD 项目：若确实搬了函数，在文件头注明来源与许可。
