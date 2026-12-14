<p align="center">
  <img src="docs/app-icon.png" width="120" height="120" alt="Tactor Logo" />
</p>

<h1 align="center">Tactor</h1>

<p align="center">
  <strong>将 iPad 化身为 Mac 的高精度专业数位板与多点触控板</strong>
</p>

<p align="center">
  <a href="#核心特性">特性</a> •
  <a href="#界面预览">预览</a> •
  <a href="#快速上手">快速上手</a> •
  <a href="#连接方式">连接方式</a> •
  <a href="#架构与技术栈">架构</a> •
  <a href="#系统与硬件要求">系统要求</a> •
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B%20%7C%20iPadOS%2017.5%2B-blue?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Swift-6.0-orange?style=flat-square&logo=swift" alt="Swift" />
  <img src="https://img.shields.io/badge/Version-1.5.0-informational?style=flat-square" alt="Version" />
  <img src="https://img.shields.io/badge/RTT-~1.4ms%20(USB)-brightgreen?style=flat-square" alt="RTT" />
  <img src="https://img.shields.io/badge/Security-E2EE%20(AES--GCM--256)-blueviolet?style=flat-square" alt="Security" />
  <img src="https://img.shields.io/badge/License-MPL--2.0-blue?style=flat-square" alt="License" />
</p>

---

**Tactor** 是一款开源的 macOS 与 iPadOS 跨端效率套件，通过自研的零分配低延迟协议将你的 iPad 变成 Mac 的**专业压感数位板**与**大面积多点触控板**——无需向 iPad 串流压缩视频画面。

支持 **240 Hz 聚合笔触采集**、**USB-C (`usbmuxd`) 有线直连**（传输往返 RTT 低至 ~1.4–1.8 ms，无需局域网或 Wi-Fi）、**Wi-Fi / AWDL Bonjour 自动发现**、**Apple Pencil Pro 全套硬件扩展**（轻捏、侧旋、悬停、触感反馈）、双向可视化**区域映射**，以及全链路端到端加密（**Ed25519 + X25519 + HKDF-SHA256 + AES-GCM-256**）。完整延迟流水线分析详见 [docs/latency.md](docs/latency.md)。

<p align="center">
  <img src="docs/ipad-simulator.png" width="58%" alt="Tactor 主工作区（ExpressKeys 侧边栏与当前映射边界）" style="border-radius: 8px;" />
  <img src="docs/settings-merged.png" width="39%" alt="主工作区旁锚定的六大分类 Settings 检视器" style="border-radius: 8px;" />
</p>

---

## 🌟 核心特性

### 1. 🎨 专业级 Apple Pencil 与数位板引擎
* **240 Hz 聚合采样与局部墨迹预测**：基于原生 `UIEvent.coalescedTouches` 捕获子帧级笔触，并结合 `TransientInkLayer` 在本地进行毫秒级瞬时墨迹渲染，落笔跟手无迟滞。
* **Apple Pencil Pro 硬件扩展**：
  * **侧旋（Barrel Roll）**：实时向 macOS 注入笔杆旋转角度（`rollAngle`）。
  * **轻捏（Squeeze）与双击（Double-Tap）**：配合触感反馈呼出环形快捷工具盘（`Brush` / `Eraser` / `Picker` / 可选 `Undo`），或触发任意自定义 Mac 快捷键、系统动作、工具切换与多步宏。
  * **悬停与倾角（Hover &amp; Tilt）**：高精度悬停光标跟踪，并同步俯仰角与方位角倾斜投影。
* **独立压感曲线编辑器（`PressureCurveSheetView`）**：提供 `Natural`、`Soft`、`Hard`、`Custom` 四种 256 点三次贝塞尔 LUT 映射，自带 **Before vs Current** 本地试笔对比画板，并支持同步至 Mac 端实时验证。
* **抗抖动与纯笔防误触**：支持 0–100% 动态平滑滤波以滤除手部微颤，并可开启纯手写笔模式（Palm Rejection）屏蔽手掌电容误触。

### 2. 🪟 专注主工作区、首次配对引导与统一状态机
* **低干扰工作室视觉规范（`TactorTheme` &amp; `MacDesignSystem`）**：通过 WCAG 2.2 AA 对比度校验的深色、浅色与高对比度主题，让有效输入面成为绝对视觉中心，仅在状态变化或边界操作处呈现强调色。
* **首次启动配对引导（`ConnectMacView`）**：在未配对状态下直接展示清晰的 **Connect your Mac** 引导页，附带 Mac 菜单栏操作示意图、扫码配对、USB-C 直连与手动 IP 入口，避免空工作区造成困惑。
* **可用性优先的跨端统一状态（`SessionPresentationState`）**：把“当前能否输入”放在主标题首位，并在异常时给出明确恢复动作——`Ready`、`Allow control on <Mac>`、`Keyboard mode — Touch & Pencil paused`、`Reconnecting…`、`Host Busy`（`0x05`）与 `Pairing Required`（`0x06`）。
* **稳态画布几何**：无论是折叠/展开可左右互换的 **ExpressKeys + Touch Ring** 侧边栏、呼出六大分类 **Settings 检视器**（`Touchpad`、`Pencil`、`Area Mapping`、`Shortcuts & Profiles`、`Connection`、`General`），还是切换内置修饰键与功能键条的**软键盘模式**，底层画布映射矩形保持稳定不漂移。

### 3. 📐 双向可视化区域映射与四角校验
* **双端独立映射编辑器**：支持在 iPad 端（`AreaMappingEditorView`）或 Mac 端（`AreaMappingView`）同步调节映射区域，Mac 端还可点击 **Select on Screen…**（`ScreenRegionPickerOverlay`）在任意桌面显示器上直接拉出全屏十字线框选子区域。
* **多屏拓扑与 iPad 感应子区**：Mac 目标区支持 `All Displays`、`Main Display`、指定显示器或自定义像素矩形；iPad 感应区支持 `100%`、`75%`、`BL 50%`、`BR 50%` 预设及四角自由拖拽缩放。
* **等比锁定、旋转与左手模式**：可开启 **Force Proportions**（1:1 物理纵横比锁定并可视化裁剪死区），支持 `0°`/`90°`/`180°`/`270°` 旋转与左手反转。
* **四角与中心落点测试（`MappingCornerPoint`）**：在 iPad 映射编辑器内点击 `TL`、`TR`、`Center`、`BL`、`BR`，即可将 Mac 光标精准定位到对应边界点进行校准，且不会误点文档。

### 4. 🖐️ 拟真触控板、应用专属配置与手势目录同步
* **原生 1~5 指多点触控**：支持单指移动与点击、双指自然/传统方向滚动与右键、三指拖移以及四/五指系统手势。
* **双模手势安全引擎**：开启 iPadOS **引导式访问（Guided Access）** 后自动进入全屏无边界的 **Full Native 模式**；未开启时自动启用 **Safe Mode** 安全边距与锁区保护，防止误切桌面。
* **应用专属 Profile 与分域继承（`ProfileOverrideFlags`）**：通过 `0x09 activeApplication`（结合 `0x18 runningApps`）自动随 Mac 前台应用切换配置，并允许每个应用独立选择继承全局配置或单独覆写 **压感曲线**、**区域映射**、**ExpressKeys** 或 **Pencil 手势**。
* **Mac 手势目录同步（`0x17`）与可视化动作编辑器（`ActionEditorView`）**：自动把 Mac 端 `GestureMapper` 配置的快捷键宏、AppleScript 或命令行脚本同步到 iPad 端选择列表，并支持在 iPad 上可视化编排多步延时宏与自定义多指触控序列（`GesturePattern`）。

### 5. ⚡ 极速低延迟传输、零丢包可靠性与端到端加密
* **USB-C `usbmuxd` 与有线信标发现**：基于 `USBProxy` 原生隧道与 UDP `8899` 有线发现信标，提供低至 ~1.4–1.8 ms 的 RTT（120 Hz ProMotion 屏幕端到端约 9–14 ms），无 Wi-Fi 环境下亦可直连与扫码配对。
* **Wi-Fi / AWDL Bonjour 与多机目标对齐**：自动发现局域网主机，并将 UDP 数据流严格锁定至当前 TCP 握手目标（`resolvedTarget`），杜绝多台 Mac 串台。
* **离散状态零丢包机制**：离散状态事件（`isStateEvent`：落笔/抬笔、按键点击、快捷键、自定义手势）豁免连续流背压丢弃，由 `StateResendEngine` 缓存完全相同的 56 字节密文信封按原 `seq` 重传，配合 Mac 端 `0x50 hostAck` 重复包补发、100 ms 状态心跳与 500 ms `HostWatchdog`，杜绝卡键或抬笔拖尾。
* **严格密码学防护**：双向 **Ed25519** 身份验证 + 临时 **X25519** + **HKDF-SHA256** 定向密钥 + **AES-GCM-256**，配合零堆分配 28 字节 `VPadPacket` 与 128 包滑动位图 `ReplayWindow`。

### 6. 📁 加密拖拽传文件
* 支持将 iPad 上的文件直接发送至 Mac，经过 `VPadFileNameSanitizer` 路径安全清洗、64 KiB 分片加密流传输、取消通知（`0x34 fileAbort`）与 SHA-256 哈希校验后落盘。

---

## ⚖️ 方案横向对比

Tactor 专注于**纯数字化手写与触控输入协议**，不传输压缩视频流，因此免去了视频编解码带来的画质损失、高发热与画面延迟。

| 特性 / 解决方案 | Tactor | Apple Sidecar | 通用控制 (Universal Control) | Astropad Studio | Duet Display |
|---|:---:|:---:|:---:|:---:|:---:|
| **核心定位** | 专业数位板与触控板 | 屏幕镜像与扩展 | 跨设备光标共享 | 专业数位板 | 第二便携显示屏 |
| **视频流开销** | **无**（直接看 Mac 屏幕绘图） | 较高（H.264/HEVC 串流） | 无 | 较高（专有视频流） | 较高（虚拟屏幕驱动） |
| **Apple Pencil Pro 硬件特性** | **全面支持**（侧旋/轻捏/悬停/触觉反馈） | 仅基础压感/倾角 | 不支持 Mac 绘图应用 | 待实测 | 仅基础压感 |
| **输入协议与采样率** | 240 Hz 聚合 UDP（E2EE 加密） | 系统内部 IPC | 系统内部 IPC | 专有 TCP/USB | 专有协议 |
| **往返传输 RTT（USB 直连）** | **~1.4–1.8 ms**（详见 [docs/latency.md](docs/latency.md)） | ~15–30 ms 画面往返 | ~5–12 ms | 待实测 | ~20–40 ms |
| **自定义压感曲线与区域映射** | **支持**（三次贝塞尔 LUT + 双向映射器） | 不支持 | 不支持 | 支持 | 仅有限映射 |
| **多点触控板模式** | **支持**（1–5 指手势 + 自定义序列） | 不支持 | 不支持 | 不支持 | 仅有限模拟 |
| **开源协议与商业模式** | **完全开源 (MPL-2.0)** | 苹果闭源独占 | 苹果闭源独占 | 商业订阅制 | 商业订阅制 |

---

## 📸 界面预览

以下 iPad 界面图均实拍自 **iPad Air 11-inch (M2)** 原生横屏分辨率（`2360 × 1640`），并附带 macOS 状态栏扫码配对窗口；上方主图为连接态主工作区与锚定显示的六大分类 Settings 检视器。

<table style="width:100%; text-align:center;">
  <tr>
    <td width="50%">
      <img src="docs/ipad-connect.png" alt="首次启动 Connect your Mac 引导页" />
      <br /><b>首次配对引导 · Connect your Mac</b>
    </td>
    <td width="50%">
      <img src="docs/ipad-liquid-radial.png" alt="Pencil Pro 轻捏环形工具盘" />
      <br /><b>Pencil Pro 轻捏环形快捷工具盘</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/area-mapping-editor.png" alt="双向区域映射与四角校验编辑器" />
      <br /><b>双向区域映射编辑器与四角校验</b>
    </td>
    <td width="50%">
      <img src="docs/pressure-curve-editor.png" alt="压感曲线编辑器与本地试笔对比" />
      <br /><b>压感曲线编辑器与本地试笔对比</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/keyboard-layout.png" alt="软键盘触控暂停保护层与快捷栏" />
      <br /><b>软键盘模式 · 触控暂停保护层与修饰键栏</b>
    </td>
    <td width="50%">
      <img src="docs/function-pad.png" alt="Function Keys 与 Mac 系统控制" />
      <br /><b>F1–F12 功能键与 Mac 系统级控制中心</b>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/pairing-qr.png" width="340" alt="Mac 端二维码配对" />
      <br /><b>Mac 状态栏一次性加密二维码配对</b>
    </td>
  </tr>
</table>

---

## 📚 技术架构与深度文档

深入了解 Tactor 的底层协议设计、安全模型、延迟测试基准与驱动分析：

- [通信协议规范 (v2)](docs/protocol.md)：完整 TCP `8889` / UDP `8888` 报文格式、56 字节 UDP 信封、28 字节 `VPadPacket` 布局、128 包滑动窗口、Windows `InjectSyntheticPointerInput` 与 Linux `/dev/uinput` 适配指南及实测校验向量。
- [延迟测量基准与流水线解析](docs/latency.md)：往返 RTT 与端到端“笔尖到光标”延迟拆解，附带 `Tools/latency-bench` 测试工具（`make latency-bench`）。
- [安全性架构与威胁模型](docs/security.md)：Ed25519 + X25519 双向认证、QR v2 配对令牌、128 包防重放窗口与文件传输沙箱校验。
- [专业创作软件兼容性矩阵](docs/compatibility.md)：Krita、Photoshop、Affinity、Clip Studio Paint、Blender 等创作软件的兼容性追踪。
- [DriverKit 虚拟 HID 驱动可行性分析](docs/driverkit_feasibility.md)：`IOUserHIDDevice` 与 `CGEvent` 合成事件注入架构评估。

---

## 🛠️ 系统与硬件要求

| 设备 | 最低要求 | 推荐配置 |
|:---|:---|:---|
| **Mac (主机端)** | macOS 14.0 (Sonoma) 及以上 | macOS 15+ / Apple Silicon (M 系列芯片) |
| **iPad (客户端)** | iPadOS 17.5 及以上 | iPad Pro / iPad Air (支持 Apple Pencil Pro / 240 Hz 采样) |
| **手写笔** | Apple Pencil (一代/二代/USB-C) | Apple Pencil Pro (支持悬停、压感、轻捏、侧旋与触感) |
| **连接介质** | Wi-Fi / AWDL 局域网 | 支持数据传输的 USB-C 线缆（~1.4–1.8 ms RTT） |

---

## 🚀 快速上手

### 1. 编译与运行 Mac 主机端

本项目使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 管理工程配置，全面启用 Swift 6 严格并发检查（`SWIFT_STRICT_CONCURRENCY: complete`）。

```bash
# 1. 克隆代码仓库
git clone https://github.com/Lambda-404/Tactor.git
cd Tactor

# 2. 运行 VPadProtocol 与 MacHostTests 单元测试
make test

# 3. 生成 Xcode 工程并编译 MacHost Release 应用包
make build

# 4. 以开发模式运行 Mac 主机端 (文件接收目录位于 build/tactor_uploads)
make run-dev
```

> **首次运行权限提示**：
> - **辅助功能权限（Accessibility）**：用于向 macOS 注入光标移动、数位笔笔触、点击与键盘 `CGEvent` 事件。
> - **本地网络权限（Local Network）**：用于 Bonjour 服务发现与加密局域网/有线链路通信。

### 2. 部署到 iPad

#### 方式 A：通过 Xcode 安装（推荐）
1. 执行 `make generate` 生成 `Tactor.xcodeproj`。
2. 打开 `Tactor.xcodeproj`，选择 `iPadClient` Scheme。
3. 在 **Signing &amp; Capabilities** 中选择你的 Apple 开发者账号（个人免费账号即可）。
4. 连接 iPad 并选为运行目标，点击 **Run** 即可安装启动。

#### 方式 B：通过命令行部署
```bash
make generate

UDID=<你的-iPad-UDID>
TEAM=<你的-Apple-Team-ID>

xcodebuild -project Tactor.xcodeproj -scheme iPadClient -configuration Debug \
  -destination "platform=iOS,id=$UDID" -derivedDataPath /tmp/TactoriPadDevice \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build

xcrun devicectl device install app --device "$UDID" /tmp/TactoriPadDevice/Build/Products/Debug-iphoneos/Tactor.app
xcrun devicectl device process launch --device "$UDID" com.tactor.iPadClient
```

> **提示**：首次运行自签名真机应用，请在 iPad 的 **设置 → 通用 → VPN 与设备管理** 中信任开发者证书，并在 **设置 → 隐私与安全性** 中开启“开发者模式”。

---

## 🔌 连接方式

### 1. USB-C 有线直连模式（推荐，RTT 约 1.4–1.8 ms）
1. 使用支持数据传输的 USB-C 线缆连接 Mac 与 iPad（若 iPad 弹出“信任此电脑”请点击“信任”）。
2. 首次启动可直接使用 Mac 状态栏 **Pair iPad…** 扫码配对（无 Wi-Fi 环境下同样适用），或点击 **Use USB Cable**。
3. 应用将通过 `usbmuxd` 或本地链路（`169.254.x.x`）自动建立通道，顶部状态胶囊显示 `USB`。

### 2. Wi-Fi / AWDL 与 Direct IP 模式
1. 确保 Mac 与 iPad 位于同一 Wi-Fi 局域网（或在 **Connection Options** / **Settings → Connection** 中选择 **Direct IP Address**）。
2. 在 Mac 顶部状态栏点击 Tactor 图标并选择 **Pair iPad…**。
3. 在 iPad 端点击 **Scan pairing code** 扫描二维码即可完成加密配对。

---

## 💡 进阶技巧：配合“引导式访问”获得纯净多指触控体验

为防止 iPadOS 底部或边缘系统手势干扰触控板操作：

1. 前往 iPad **设置 → 辅助功能 → 引导式访问**，将其开启并启用“辅助功能快捷键”。
2. 打开 Tactor 后，**连按三次电源键/顶部按钮**启动引导式访问。
3. Tactor 会自动识别并进入 **Full Native 全手势模式**——安全边距指示自动隐藏，1~5 指系统手势可无阻碍触发。

---

## 🔧 常见问题与排错指南

#### 1. Mac 端对 Pencil 笔触或触控无响应
- 若未授权辅助功能，已连接的 iPad 顶部会实时显示 **Allow control on &lt;Mac&gt;** 提示横幅，提供 **Show steps** 步骤指引与 **Check again** 复检按钮。
- 请在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选 `Tactor`。
- 如需重置系统的辅助功能权限缓存，可在终端运行：
  ```bash
  tccutil reset Accessibility com.tactor.MacHost
  ```
- 重新授权后重启 Mac 端 `Tactor`。

#### 2. USB-C 直连无响应或提示 `Host Busy` / `Pairing Required`
- 请确认线缆支持高速数据传输（非仅充电线），且已在 iPad 上点击“信任”。
- **Host Busy（`0x05`）**：该 Mac 已被另一台 iPad 占用，断开对方连接后点击 **Retry** 即可。
- **Pairing Required（`0x06`）**：需点击 Mac 状态栏 **Pair iPad…** 重新扫码完成 Ed25519 公钥信任绑定。

#### 3. Wi-Fi 模式下无法自动发现主机
- 确保两端处于同一子网/VLAN，且 Mac 防火墙未拦截 UDP `8888`、TCP `8889`（及有线信标 UDP `8899`）。
- 在隔离组网的企业/校园 Wi-Fi 下，建议优先使用 **USB Cable** 或 **Direct IP Address**。

#### 4. 笔迹抖动或手掌误触
- 前往 **Settings → Pencil**，开启 **Pen-only input**（纯手写笔防误触），并调高 **Stabilization（抗抖动平滑）**。

---

## 🏗️ 架构与技术栈

```text
Tactor/
├── Packages/VPadProtocol/                # 核心通信协议库 (SPM)
│   ├── VPadPacket.swift                  # 28 字节紧凑报文定义 (Zero-Heap-Allocation)
│   ├── VPadFrames.swift                  # TCP 帧编解码、DisplayMetricsPayload、GestureCatalog 与 RunningApps
│   ├── AreaMapping.swift                 # 屏幕范围、iPad 感应区、旋转与四角校验数学模型
│   ├── PressureCurve.swift               # 256 点三次贝塞尔压感 LUT
│   ├── Profile.swift                     # 应用专属配置与 ProfileOverrideFlags 分域覆写
│   ├── Action.swift                      # 快捷键、系统动作、工具切换与多步宏统一模型
│   ├── CryptoManager.swift               # X25519 + HKDF + AES-GCM-256 会话加解密引擎
│   ├── Handshake.swift                   # 双向认证 v2 Ed25519/X25519 握手协议
│   ├── IdentityKey.swift                 # 基于 Keychain 的 Ed25519 长期身份密钥
│   ├── Pairing.swift                     # PairingPayloadV2 二维码 URI 与一次性 PairingTokenManager
│   ├── ReplayWindow.swift                # 128 包滑动位图防重放过滤器
│   ├── StateResendEngine.swift           # 缓存原始密文的同 seq 状态事件重传引擎
│   ├── FileReceiver.swift                # 分片接收与 SHA-256 校验落盘引擎
│   ├── LatencyMetrics.swift              # 延迟分位数 (p50/p95/p99) 与 RFC 3550 抖动统计
│   └── VPadConstants.swift               # 事件码、帧类型、握手错误码、位掩码与端口规范
├── MacHost/                              # macOS 状态栏服务端
│   ├── MacHostApp.swift                  # MenuBarExtra 菜单栏状态、配对与设置窗口管理
│   ├── MacDesignSystem.swift             # macOS 端 WCAG 2.2 AA 色板与材质规范
│   ├── UDPServer.swift                   # UDP 8888 解密循环与重复包 ACK 补发
│   ├── TCPServer.swift                   # TCP 8889 控制信道、双向映射/目录同步与文件接收
│   ├── USBProxy.swift                    # 基于 usbmuxd 的 USB 有线隧道桥接
│   ├── HostBeacon.swift                  # UDP 8899 有线直连发现信标
│   ├── EventInjector.swift               # CGEvent 触控/数位笔/键盘注入与黑屏唤醒
│   ├── HostWatchdog.swift                # 500 ms 超时自动释放卡死按下状态
│   ├── AreaMappingView.swift             # 多屏拓扑与双向数位板区域映射配置窗口
│   ├── ScreenRegionPickerOverlay.swift   # 跨桌面全屏半透明十字线区域框选器
│   ├── GestureMapper.swift               # 自定义手势 ID -> 按键宏 / 脚本执行引擎
│   ├── GestureMapView.swift              # Mac 端多指手势映射编辑窗口
│   ├── PairingView.swift                 # QR v2 配对窗口与已配对设备审批管理
│   └── AccessibilityManager.swift        # 辅助功能授权轮询与实时状态同步
├── MacHostTests/                         # MacHost 与 iPad 状态机单元测试
│   ├── DesignSystemTests.swift           # WCAG 2.2 AA 对比度自动化校验
│   ├── EventInjectorTests.swift          # CGEvent、区域映射与看门狗测试
│   └── IPadStateMachineTests.swift       # SessionPresentationState、配对事务与映射草稿测试
├── iPadClient/                           # iPadOS 客户端
│   ├── ConnectMacView.swift              # 首次配对引导、ConnectionOptionsSheet 与权限步骤弹窗
│   ├── SessionPresentationState.swift    # 跨端可用性与恢复动作统一状态机
│   ├── SessionCoordinator.swift          # 连接生命周期、双向同步与 App Profile 调度
│   ├── HardwareWorkspaceView.swift       # 主工作区画布、ExpressKeys 侧边栏、Touch Ring 与浮层
│   ├── HybridCanvasView.swift            # 240 Hz 笔触采集、手势识别与映射边界渲染
│   ├── TransientInkLayer.swift           # 低延迟本地预测墨迹渲染层
│   ├── PencilProManager.swift            # Apple Pencil Pro 轻捏、双击与侧旋处理
│   ├── GestureEngine.swift               # 多指手势与自定义触控序列识别器
│   ├── WorkspaceSettingsView.swift       # 六大分类 Settings 检视器、Profile 与 ExpressKeys 编辑器
│   ├── AreaMappingEditorView.swift       # 独立双向区域映射与四角校验编辑器
│   ├── AreaMappingDraftController.swift  # 映射草稿校验与变更状态控制器
│   ├── PressureCurveSheetView.swift      # 独立压感曲线编辑器与本地试笔对比区
│   ├── ActionEditorView.swift            # 快捷键、多步宏与自定义多指手势编辑器
│   ├── TouchpadSettingsView.swift        # 触控板速度曲线、预设与手势绑定设置
│   ├── TactorTheme.swift                 # 深色/浅色/高对比度色相偏移主题规范
│   ├── HardwareDesignSystem.swift        # 键帽、面板与硬件控件设计语言
│   ├── UDPClient.swift                   # 离散事件豁免门控的高吞吐 UDP 发送管道
│   ├── TCPFileClient.swift               # TCP 控制流、目标对齐与加密文件上传客户端
│   └── QRScannerView.swift               # 相机扫码与 v2 配对载荷解析器
└── Tools/                                # 开发者工具
    ├── latency-bench/                    # 回环与实时认证 RTT 延迟基准测试 CLI
    └── TabletEventInspector/             # macOS 数位板 CGEvent 诊断工具
```

---

## 📄 开源许可证

本项目基于 [Mozilla Public License 2.0 (MPL-2.0)](LICENSE) 开源。

你可以自由使用、修改及分发本项目源码；对现有 MPL 源码文件的任何修改须继续以 MPL-2.0 协议公开，同时完全兼容 App Store 分发与独立跨平台 Host 实现。欢迎提交 Issue 与 Pull Request 共同完善！
