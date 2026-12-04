# SnapKit

原生 macOS 截图与标注工具。Swift + AppKit + ScreenCaptureKit，无第三方依赖、无 Electron、无遥测。

当前版本 **0.1.0**，目标是把「截图 → 标注 → 复制/保存」这条最小闭环做扎实。

## 轻量化

- Release 安装包约 **1 MB**（本机 `1.0 MB`），可执行文件约 `770 KB`；没有第三方库、没有内嵌运行时、没有 Electron/WebView。
- 空闲 physical footprint 约 **21–22 MB**（Activity Monitor 的“内存”口径）；RSS 里的共享系统框架页不算应用私有内存。
- 截图、标注、复制/保存的峰值由截图像素数决定，通常每份全尺寸位图约 `4 bytes/px`；多屏选区会同时冻结各屏，峰值是各屏之和。没有标注时复制/保存直接复用原图，避免再复制一份。
- 剪贴板只编码 PNG；保存用 ImageIO 直接写文件，避免先构造整张 PNG `Data`。
- 不做截图历史、缩略图缓存或后台索引；只有用户明确保存的文件会落盘。
- `.build/` 是开发缓存（本机约 `500 MB`），不属于安装包；需要释放时执行 `swift package clean`，不影响 `/Applications/SnapKit.app`。

## 已实现

- 菜单栏常驻；开发期可在设置里打开 Dock 图标（默认开，日常可关）
- 三种截图：区域、窗口、全屏
- 选区界面：多屏、Retina 原生像素、冻结首帧（取色和裁剪用同一张图）；不压暗全屏，只给窗口/选区加浅灰，绿色高对比描边；尺寸提示、Esc 取消
- 取色器：遮罩内实时显示指针坐标与色值；默认 HEX，按一下 Shift 切换 RGB/HEX 并保持；按 `C` 复制当前色值并立即退出截图，不等待区域确认（不再使用 ⌘C）
- 窗口吸附：区域/OCR 模式下鼠标未按下时自动高亮光标下的窗口，单击直接截窗口或识别；按住拖拽仍是自由选区
- 全局快捷键：默认 `⌃⌥A` / `⌃⌥W` / `⌃⌥F` / `⌃⌥O` / `⌃⌥P`，可在设置里录制修改（必须含 ⌃ 或 ⌥，避免占用 ⌘C/⌘V 这类应用内快捷键）
- 设置里显示每个快捷键的状态：已注册 / 系统占用 / 注册失败 / 按下无响应
- 快捷键冲突检测：可选授权“输入监控”，按下组合后若本应用没收到，会标记为“按下无响应”
- OCR 选区同样不压暗，只给窗口/选区加浅灰；识别失败不会覆盖剪贴板
- 原位标注：截图保留在屏幕原位置，底部浮出工具条，不再另开居中编辑窗口；不压暗屏幕其他内容，截图边缘带阴影，像 pin 在桌面上；默认工具为“鼠标”，可直接拖动截图；工具栏默认隐藏，鼠标进入截图/工具条才显示
- 工具：矩形、椭圆、线条、箭头、铅笔、马克笔、文字、马赛克；可选颜色与粗细
- 标注二次编辑：选中某个绘图工具后，点击同类型已绘制形状即可选中并拖动；选中后显示 8 个控制点（矩形、椭圆、文字、铅笔、马克笔、马赛克），拖拽即可改变形状；线条和箭头只用两个端点；`Del` 删除，`⌃⇧C` / `⌃⇧V` 复制/粘贴，按住 `⌃` 拖拽直接克隆；改颜色/粗细会应用到当前选中形状
- 鼠标在截图内滚动：未选中标注时按滚轮/触控板缩放整张截图（围绕指针缩放），缩放百分比跟随截图左上角（拖动截图后也跟着移动）；**选中标注后滚轮调节该标注线宽**，不缩放截图；未选中时 `⌥ + 滚轮` 也可调线宽，粗细滑杆同步变化；缩放时降低阴影/采样开销避免卡顿
- 文字识别：工具条「识别文字」按钮，用本机 Vision 识别整张截图，识别结果直接复制为纯文本；不弹选框、不做二次编辑
- 快速 OCR：`⌃⌥O` 进入不压暗的文字选框，默认高亮鼠标下窗口，单击/回车确认，或拖拽选区；直接识别并复制；成功/失败用轻量浮窗提示，不打开编辑器
- 剪贴板钉图：`⌃⌥P` 或菜单栏「钉住剪贴板」，把剪贴板里的图片钉在指针附近；纯文字会白底渲染成图片再钉；钉住后可继续标注、复制、保存
- 撤销/重做（⌘Z / ⇧⌘Z）
- 复制到剪贴板（回车 / ⌘C）、另存 PNG（⌘S）；工具条右侧也有保存/复制/取消
- 取消截图：任何时刻 Esc、工具条关闭按钮、非编辑状态右键、其他应用被激活（后者可在设置“行为”里关闭）
- OCR 完全离线：`VNRecognizeTextRequest`，`.accurate`，`zh-Hans` + `en-US`，不上传图片
- 屏幕录制权限检查与系统设置跳转

## 构建与运行

需要 macOS 14+ 和 Swift 6 工具链（命令行工具即可，不强制完整 Xcode）。

```bash
cd snapkit
./scripts/run.sh          # 编译、签名、安装到 /Applications 并启动
```

`run.sh` 会优先装到 `/Applications/SnapKit.app`（方便从启动台/Dock 启动）；
没有写权限时退回 `~/Applications/SnapKit.app`。只打包不安装：

```bash
./scripts/build-app.sh release
open build/SnapKit.app
```

启动后图标出现在菜单栏（相机取景框）。首次截图需要在
「系统设置 → 隐私与安全性 → 屏幕录制」里勾选 SnapKit，然后重启应用。

想启用快捷键冲突检测：设置 →「快捷键冲突检测」→「授权…」，
在「系统设置 → 隐私与安全性 → 输入监控」里勾选 SnapKit，然后重启应用。
这项权限只用于旁路监听按键，判断按下组合后本应用是否真的响应，不拦截按键。

## 固定签名（推荐，避免重编译后重新授权）

ad-hoc 签名的 designated requirement 是 `cdhash`，每次重新编译都会变，
屏幕录制授权随之失效。用固定证书签名后，TCC 记录的是「bundle id + 证书」，
重编译不受影响。

一次性创建本地证书：

1. 打开「钥匙串访问」→ 菜单「钥匙串访问」→「证书助理」→「创建证书…」
2. 名称：`SnapKit Local Signing`；身份类型：**自签名根证书**；证书类型：**代码签名**。
3. 勾选「让我覆盖默认值」，有效期 3650 天，继续到底。
4. 双击生成的证书 →「信任」→ 把「代码签名」设为「始终信任」。

之后 `scripts/build-app.sh` 会自动检测并使用该证书（也可用环境变量
`SNAPKIT_SIGN_IDENTITY` 指定其他名称）。首次换证书后，需要在系统设置里
删除旧的 SnapKit 记录，用 `+` 重新添加 `build/SnapKit.app` 并授权一次；
之后再重编译就不用重复授权。

没有证书时构建脚本会退回 ad-hoc，功能不变，只是每次重编译后要删掉旧记录、
重新添加应用再授权。

## 自检

不依赖屏幕权限的核心链路自检（坐标裁剪 + 标注合成）：

```bash
./.build/debug/SnapKit --selftest
# 输出 /tmp/snapkit-selftest.png
```

以应用 bundle 身份检查权限并真实采集一次：

```bash
open -W build/SnapKit.app --args --doctor
cat /tmp/snapkit-doctor.txt
# 成功时输出 /tmp/snapkit-doctor.png
```

区域 / 窗口 / 快捷键 / 界面自检（会真实截屏，需要已授权）：

```bash
open -W build/SnapKit.app --args --region-test   # 模拟 800×600 选区，输出原位编辑快照
open -W build/SnapKit.app --args --window-test   # 抓一个窗口，输出原位编辑快照
open -W build/SnapKit.app --args --hotkey-test   # 真实注册五个全局热键
./.build/debug/SnapKit --snapshot-ui             # 原位工具条/设置界面快照
./.build/debug/SnapKit --snapshot-ui --snapshot-inline     # 原位工具条快照
./.build/debug/SnapKit --snapshot-ui --snapshot-selection  # 取色 HUD 快照
./.build/debug/SnapKit --snapshot-ui --snapshot-conflict   # 快捷键冲突状态快照
```

结果分别写到 `/tmp/snapkit-*-test.txt` 和 `/tmp/snapkit-*.png`。

设置里的快捷键状态说明：

- `已注册`：本应用成功拿到这个组合。
- `系统占用` / `注册失败`：与 macOS 自带快捷键相同，或 Carbon 注册失败，需要换一个。
- `按下无响应`：已授权输入监控，旁路监听到组合被按下，但本应用没有收到 Carbon 事件，
  通常是被其他软件占用；换一个组合即可。
- macOS 没有公开接口枚举**其他应用**注册的全局热键。未授权输入监控时，仍可用
  “按下组合后有没有出现 SnapKit 遮罩”来判断；授权后会自动标记无响应。

## 目录结构

```
SnapKit/
  App/          AppDelegate、菜单栏、热键注册
  Capture/      ScreenCaptureKit 采集、窗口命中、截图流程
  Selection/    全屏选区遮罩（冻结首帧、取色 HUD、区域/窗口模式）
  Editor/       标注模型、渲染、原位画布、浮动工具条、OCR、导出
  Settings/     设置窗口、快捷键录制控件
  Support/      偏好、Carbon 热键、输入监控、权限、键位
docs/
  REFERENCES.md 能力 → 参考项目/源码位置索引（新增功能前先看）
scripts/
  build-app.sh  编译 + 组装 .app + 固定证书签名
  run.sh        重新构建、安装到 /Applications 并启动
  make-icon.swift 生成 AppIcon.icns
```

## 已知限制

- 没有长截图、录屏、美化、历史记录——这些在 `docs/REFERENCES.md`
  里已经标好参考实现，按需加。
- OCR 只做整图纯文本复制，不提供框选、文本层选择或二次编辑；复杂多栏排版、低对比度、
  小字、旋转文字和手写体仍可能漏字或顺序不理想。
- 选中的标注支持移动、8 点变形、改色/粗细；已提交的文字内容不能再次编辑，但文字框可以横向/纵向拉伸；文字标注为单行。
- 截图支持鼠标拖动与滚轮缩放；缩放比例是临时视图状态，不影响导出的原图像素。
- 本地使用自签名证书 `SnapKit Local Signing`，构建脚本自动签名；本机重编译不会掉授权。
  换证书或换机器时需要重新授权一次。分发给别人的 Mac 仍需对方信任证书/右键打开，
  且每台机器各自授权一次；正式分发应换 Developer ID 并公证。

## 参考与许可

实现思路参考了 capcap、Capso、Snapzy、ScrollSnap 等 MIT/BSD 项目，
具体到文件和 API 的索引见 [`docs/REFERENCES.md`](docs/REFERENCES.md)。
GPL 项目（macshot、snow-shot、flameshot）只做交互参考，不复制代码。

本项目 MIT。
