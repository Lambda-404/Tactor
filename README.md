<p align="center">
  <img src="docs/app-icon.png" width="120" height="120" alt="VirtualTabletPad Logo" />
</p>

<h1 align="center">VirtualTabletPad</h1>

<p align="center">
  <strong>Transform your iPad into a high-precision Apple Pencil graphics tablet & multi-touch trackpad for Mac</strong>
</p>

<p align="center">
  <a href="#key-features">Features</a> •
  <a href="#screenshots">Screenshots</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#connection-modes">Connections</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#requirements">Requirements</a> •
  <a href="README_ZH.md">简体中文</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B%20%7C%20iPadOS%2017.5%2B-blue?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Swift-6.0-orange?style=flat-square&logo=swift" alt="Swift" />
  <img src="https://img.shields.io/badge/RTT-~1.4ms%20(USB)-brightgreen?style=flat-square" alt="RTT" />
  <img src="https://img.shields.io/badge/Security-E2EE%20(AES--GCM--256)-blueviolet?style=flat-square" alt="Security" />
  <img src="https://img.shields.io/badge/License-MPL--2.0-blue?style=flat-square" alt="License" />
</p>

---

**VirtualTabletPad** is an open-source productivity app that turns your iPad into an Apple Pencil graphics tablet and multi-touch trackpad for your Mac.

It features ultra-low round-trip latency **USB-C connectivity** (~1.4 ms RTT, no Wi-Fi or local network needed), automatic **Wi-Fi Bonjour discovery**, full support for **Apple Pencil Pro hardware gestures** (squeeze, barrel roll, hover, haptic feedback), and end-to-end encryption (E2EE). See [docs/latency.md](docs/latency.md) for full latency pipeline details.

<p align="center">
  <img src="docs/ipad-simulator.png" width="58%" alt="Liquid Glass Hardware Studio Workspace (2752x2064 iPad Pro 13-inch layout)" style="border-radius: 8px;" />
  <img src="docs/settings-merged.png" width="39%" alt="Slide-Over Inspector Drawer · Pencil and Area Mapping" style="border-radius: 8px;" />
</p>

---

## 🌟 Key Features

### 1. 🎨 Apple Pencil & Professional Tablet Engine
* **240 Hz Coalesced Capture**: Zero perceptible latency drawing powered by `UIEvent.coalescedTouches` and predictive local transient ink rendering.
* **Apple Pencil Pro Hardware Extensions**:
  * **Barrel Roll**: Synchronizes pen barrel orientation (`rollAngle`) in real-time.
  * **Squeeze & Double-Tap**: Triggers the contextual Radial Palette HUD (`Pen`, `Eraser`, `Undo`) or customizable Mac key/system/tool/macro actions with crisp haptic feedback.
  * **Hover & Tilt**: High-precision cursor hover preview, altitude, and azimuth tilt detection.
* **Hardware-grade Stabilization & Pressure Curves**: 0–100% dynamic tremor filtering; configurable cubic Bézier 256-point LUT pressure mapping (`Natural`, `Soft`, `Hard`, `Custom`).
* **Stylus-Only Palm Rejection**: Smart rejection of inadvertent palm touches during drawing sessions.

### 2. ⚡ Ultra-Low Latency Transport & Zero-Drop Reliability
* **Raw USB-C Cable (Recommended)**:
  * Leverages native `usbmuxd` TCP tunneling with round-trip time (RTT) as low as **1.4 ~ 1.8 ms** (yielding **~9–14 ms** touch-to-cursor latency on 120 Hz ProMotion displays; see [docs/latency.md](docs/latency.md)).
  * True plug-and-play without network configuration, IP routing, or Wi-Fi dependencies — including USB-C-only first-time QR pairing when no Wi-Fi is available.
* **Wi-Fi / AWDL Bonjour & Multi-Mac Target Alignment**: Auto-detects Mac hosts on your local network and aligns the UDP stream strictly with the active TCP session host (`resolvedTarget`) so multiple Macs on the same subnet never cross-wire.
* **Zero-Drop Discrete State Delivery**:
  * Discrete state events (`isStateEvent`: stylus `began`/`ended`, clicks, shortcuts, custom gestures) bypass continuous-stream backpressure (`pendingLimit`), preventing dropped pen-up events and tail hooks at 240 Hz.
  * Same-`seq` cached ciphertext envelope retransmission (`StateResendEngine`) paired with authenticated-duplicate `0x50` ACKs guarantees exactly-once execution without duplicate shortcut or gesture triggers.
  * Automatic input cleanup and zero-state reset heartbeat on iPad backgrounding, backed by a 500 ms `HostWatchdog`, eliminate stuck clicks or modifier keys.
* **Live Health & Handshake Diagnostics**: Real-time Mac Accessibility status synced over `0x16 displayMetrics` surfaces an in-app warning banner on iPad when missing, alongside explicit `Host Busy` (`0x05`) and `Pairing Required` (`0x06`) rejection alerts.

### 3. 🖐️ Virtual Trackpad with Dual-Mode Gesture Engine
* **Native 1–5 Finger Gestures**: Point, click, two-finger natural scrolling, right-click, three-finger drag/lookup, and four/five-finger Mission Control.
* **Custom Multi-Finger Gestures & Macro Editor**: Bind touch sequences (`4-tap`, `5-tap`, `4-up → 4-down`, etc.) to MacHost Gesture Map key macros, AppleScripts, or shell commands, and build custom key combinations or multi-step macros with delays.
* **Dual-Mode Gesture Safety**:
  * **Guided Access Mode**: Turns iPad into a dedicated full-screen trackpad with iPadOS edge swipes disabled.
  * **Safe Mode**: Adds safety borders, inset edge scrub tracks, and hot corners to prevent accidental iPadOS app-switching.
* **Touchpad Feel Tuning**: Configurable pointer curves, precision mode, jitter reduction, smoothing, and hold-to-drag thresholds.

### 4. 🪟 Liquid Glass Hardware Studio & Bidirectional Visual Area Mapping
* **Auto-Fill Canvas + Swappable ExpressKeys & Touch Ring Pod**: Maximized Liquid Glass drawing/trackpad surface paired with a collapsible, left/right-swappable hardware rail housing customizable **ExpressKeys**, sticky modifiers (`Cmd`/`Shift`/`Opt`/`Ctrl`/`Space`), and a multi-mode **Touch Ring** (`Brush Size`, `Zoom`, `Scroll`).
* **Floating Top Capsule & Slide-Over Inspector Drawer**: Compact telemetry pill (connection state, transport mode, active profile), quick `Function Pad` / `Keyboard` / `File Transfer` actions, and a slide-over **Inspector Drawer** (`Touchpad`, `Pencil`, `Profiles`, `Function Keys`, `Link`, `About`) that keeps the main canvas accessible.
* **Bidirectional Visual Screen & Tablet Area Mapping**:
  * **Mac Multi-Display Topology & Desktop Crosshair Picker**: Select `All Displays`, `Main Display`, a specific monitor, drag/4-corner-resize a custom screen sub-region in `AreaMappingView`, or click **Select on Screen…** (`ScreenRegionPickerOverlay`) to drag a selection box directly across any Mac desktop monitor.
  * **Interactive Tablet Portion & Force Proportions**: Adjust the active iPad sensing region (`100%`, `75%`, `BL 50%`, `BR 50%`, or free drag/resize) from either Mac or iPad, toggle **Force Proportions** (`1:1` aspect lock with diagonal-hatched deadzones), rotation (`0°`/`90°`/`180°`/`270°`), and left-handed inversion.
  * **Live Bidirectional Sync & Hot-Plug Resilience**: Edits sync immediately in both directions without Per-App Profile echo overwrites, flash the active sensing bounds on the iPad canvas for 1.5 s, auto-recover on external display hot-plug, and wake sleeping Mac displays cleanly on new input.
* **Adaptive Keyboard Mode**: Collapses the workspace into a `Keyboard Bridge Active` deck with a dual-row `F1`–`F12`, sticky modifier, and Mac system control strip.

### 5. 🔒 Cryptographic Security & Zero-Allocation Transport
* **Ed25519 + X25519 + HKDF-SHA256 + AES-GCM-256**: Mutual cryptographic identity authentication, ephemeral session key exchange, directional key schedules, automatic session rekeying before sequence overflow, and 128-bit AEAD tags.
* **Frozen 28-Byte Binary Packet (`VPadPacket`)**: Zero heap allocations in the 240 Hz hot input loop; built-in 128-packet sliding bitmap anti-replay window.

### 6. 📁 Drag & Drop File Transfer
* Send files between iPad and Mac directly with encrypted chunk streaming and SHA-256 verification.

---

## ⚖️ How VirtualTabletPad Compares

VirtualTabletPad focuses exclusively on **input digitization and gesture control** rather than compressed video display streaming.

| Feature / Solution | VirtualTabletPad | Apple Sidecar | Universal Control | Astropad Studio | Duet Display |
|---|:---:|:---:|:---:|:---:|:---:|
| **Primary Goal** | Graphics Tablet & Trackpad | Screen Extension | Cursor Sharing | Graphics Tablet | Second Display |
| **Video Stream Overhead** | **None** (Draw on Mac screen) | High (H.264/HEVC) | None | High (Proprietary video) | High (Virtual display) |
| **Apple Pencil Pro Support** | **Full** (Roll, Squeeze, Haptics) | Basic pressure/tilt | None (iPad apps only) | Unverified | Basic |
| **Input Protocol & Sampling** | 240 Hz Coalesced UDP (E2EE) | System IPC | System IPC | Proprietary TCP/USB | Proprietary |
| **Round-Trip Latency (USB)** | **~1.4 ms** (see [docs/latency.md](docs/latency.md)) | ~15–30 ms (video RTT) | ~5–12 ms | Unverified | ~20–40 ms |
| **Custom Curves & Area Mapping** | **Yes** (Bézier LUT + Bidirectional Screen/Tablet Mapper) | No | No | Yes | Limited |
| **Multi-Touch Trackpad Mode** | **Yes** (1–5 finger gestures) | No | No | No | Limited |
| **License & Privacy** | **Open Source (MPL-2.0)** | Closed source | Closed source | Proprietary Subscription | Proprietary Subscription |

---

## 📚 Technical Documentation

Deep dive into the underlying protocols, benchmarking, and architectural specifications:

- [Protocol Specification (v2)](docs/protocol.md): Complete wire format, 56-byte UDP datagram envelope, 28-byte `VPadPacket` layout, Windows `InjectSyntheticPointerInput`, and Linux `uinput` implementation notes.
- [Latency Benchmark & Pipeline](docs/latency.md): RTT vs glass-to-glass touch-to-cursor analysis and `Tools/latency-bench` loopback harness.
- [Security Architecture & Threat Model](docs/security.md): Mutual authentication, sliding window replay protection, file transfer sandbox, and parser fuzz testing.
- [Application Compatibility Matrix](docs/compatibility.md): Tested compatibility with Photoshop, Clip Studio Paint, Krita, Blender, Illustrator, and Affinity Designer.
- [DriverKit Virtual HID Feasibility](docs/driverkit_feasibility.md): Architectural analysis of `IOUserHIDEventDriver` vs `CGEvent` synthetic injection.

---

## 🔧 Troubleshooting & FAQ

#### 1. Mac does not respond to Pencil or touch input
- If Accessibility permission is missing, the connected iPad displays a live amber warning banner at the top of the workspace (automatically clearing once granted).
- Grant permission in **System Settings → Privacy & Security → Accessibility** for `VirtualTabletPad`.
- To completely reset Accessibility permissions:
  ```bash
  tccutil reset Accessibility com.vpad.MacHost
  ```
- Restart the MacHost app after re-granting permission.

#### 2. USB connection shows "Disconnected" or alerts "Host Busy" / "Pairing Required"
- Check that the USB-C cable supports data transfer (not a charge-only cable) and tap "Trust this Computer" if prompted on iPad.
- `Host Busy`: Another iPad holds the active exclusive session on the target Mac; disconnect the other client first.
- `Pairing Required`: Scan the Mac menu bar **Pair iPad…** QR code (supports USB-only or LAN pairing) to establish mutual Ed25519 trust.
- VirtualTabletPad automatically detects link-local `169.254.x.x` addresses or the native `usbmuxd` tunnel.

#### 3. Wi-Fi connection fails to discover host
- Ensure both Mac and iPad are connected to the same Wi-Fi subnet or VLAN.
- Verify your Mac's firewall is not blocking incoming UDP packets on port `8888` and TCP packets on port `8889`.
- If Bonjour discovery is blocked on managed corporate networks, use **USB-C Cable Mode** or direct QR code pairing.

#### 4. Hand tremors or unexpected palm touches
- Enable **Pen-only input (palm rejection)** in the Pencil tab to reject all capacitive finger touches while using the stylus.
- Adjust the **Stabilization** slider to smooth high-frequency hand tremors.

---

## 📸 Screenshots

All iPad screenshots below were rendered at **iPad Pro 13-inch landscape resolution (`2752 × 2064`)** on the **iOS 27.1 Simulator** runtime, alongside the macOS menu-bar pairing window. The hero images above show the Liquid Glass Hardware Studio workspace and the Pencil & Tablet Area Mapping tab of the slide-over Inspector Drawer.

<table style="width:100%; text-align:center;">
  <tr>
    <td width="50%">
      <img src="docs/ipad-liquid-radial.png" alt="Radial Palette HUD" />
      <br /><b>Pencil Pro Squeeze Radial Tool Palette</b>
    </td>
    <td width="50%">
      <img src="docs/function-pad.png" alt="Function Pad" />
      <br /><b>F1–F12 & Mac System Action Controls</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/touchpad-settings-top.png" alt="Inspector Drawer · Touchpad Settings" />
      <br /><b>Inspector Drawer · Touchpad Presets & Motion Tuning</b>
    </td>
    <td width="50%">
      <img src="docs/connection-sheet.png" alt="Inspector Drawer · Link & Transport" />
      <br /><b>Inspector Drawer · Bonjour / USB Cable / Direct-IP</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/ipad-liquid-direct.png" alt="Hardware Studio · Direct-IP Link" />
      <br /><b>Hardware Studio · Direct-IP / Cable Link</b>
    </td>
    <td width="50%">
      <img src="docs/keyboard-layout.png" alt="Adaptive Keyboard Mode" />
      <br /><b>Adaptive Dual-Row Function & Modifier Strip</b>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/pairing-qr.png" width="340" alt="Mac QR Code Pairing" />
      <br /><b>Instant QR Pairing via Mac Menu Bar</b>
    </td>
  </tr>
</table>

---

## 🛠️ System Requirements

| Component | Minimum | Recommended |
|:---|:---|:---|
| **Mac (Host)** | macOS 14.0 (Sonoma) or later | macOS 15+ / Apple Silicon (M Series) |
| **iPad (Client)** | iPadOS 17.5 or later | iPad Pro / iPad Air (Apple Pencil Pro / 240Hz ProMotion) |
| **Stylus** | Apple Pencil (1st/2nd Gen, USB-C) | Apple Pencil Pro (Hover, Squeeze, Barrel Roll, Haptics) |
| **Connection** | Wi-Fi / AWDL local network | Direct USB-C cable (~1.4 ms latency) |

---

## 🚀 Quick Start

### 1. Build and Run Mac Host

The project uses [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Swift 6 with strict concurrency.

```bash
# 1. Clone repository
git clone https://github.com/Lambda-404/VirtualTabletPad.git
cd VirtualTabletPad

# 2. Run protocol & MacHost test suites
make test

# 3. Generate Xcode project & build MacHost
make build

# 4. Launch Mac host in development mode
make run-dev
```

> **Permissions on first launch**:
> - **Accessibility**: Required to inject pointer, click, and keyboard `CGEvent`s.
> - **Local Network**: Required for Bonjour host discovery.

### 2. Deploy to iPad

#### Option A: Xcode Deployment (Recommended)
1. Run `make generate` to generate `VirtualTabletPad.xcodeproj` via XcodeGen (if not generated already).
2. Open `VirtualTabletPad.xcodeproj`.
3. Select the `iPadClient` scheme.
4. In `Signing & Capabilities`, choose your Apple Development Team (free personal accounts supported).
5. Connect your iPad, select it as destination, and press **Run**.

#### Option B: Command Line Deployment
If `VirtualTabletPad.xcodeproj` has not been generated yet, run `make generate` first:

```bash
make generate

UDID=<your-iPad-UDID>
TEAM=<your-Apple-Development-Team-ID>

# Build and sign
xcodebuild -project VirtualTabletPad.xcodeproj -scheme iPadClient -configuration Debug \
  -destination "platform=iOS,id=$UDID" -derivedDataPath /tmp/VPadBuild \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build

# Install and launch
xcrun devicectl device install app --device "$UDID" /tmp/VPadBuild/Build/Products/Debug-iphoneos/VirtualTabletPad.app
xcrun devicectl device process launch --device "$UDID" com.vpad.iPadClient
```

> **Note**: For self-signed apps, navigate to **Settings → General → VPN & Device Management** on your iPad and trust your certificate. Ensure **Developer Mode** is turned on in **Settings → Privacy & Security**.

---

## 🔌 Connection Modes

### 1. USB-C Cable Mode (Recommended, ~1.4 ms)
1. Connect Mac and iPad with a USB-C cable.
2. In VirtualTabletPad on iPad, open **Inspector Drawer → Link** and select **USB Cable**.
3. The app establishes a point-to-point link via usbmuxd / link-local (169.254.x.x). The status pill displays `Cable` with latency typically around **1.4–1.8 ms**.

### 2. Wi-Fi / AWDL Wireless Mode
1. Ensure both devices are on the same Wi-Fi network.
2. On your Mac, click the menu bar icon and select **Pair iPad…**.
3. On your iPad, tap **Scan QR** in the Link tab and aim at your Mac screen.

---

## 💡 Pro Tip: Guided Access for Seamless Gestures

To prevent iPadOS system edge gestures (such as swiping up to go home) from interfering with trackpad usage:

1. Go to iPad **Settings → Accessibility → Guided Access**, enable it, and enable the Accessibility Shortcut.
2. Open VirtualTabletPad, then **triple-click the Power / Top button** to start Guided Access.
3. The app automatically transitions to **Full Native Mode**:
   - Safety outlines and corner hot-zones hide automatically.
   - All 1- to 5-finger native gestures work without triggering iPadOS system navigation!

---

## 🏗️ Architecture

```text
VirtualTabletPad/
├── Packages/VPadProtocol/              # Core protocol library (SPM)
│   ├── VPadPacket.swift                # Frozen 28-byte binary packet (Zero heap allocation)
│   ├── VPadFrames.swift                # Encrypted TCP control payloads & DisplayMetricsPayload
│   ├── AreaMapping.swift               # Screen scope, tablet portion & proportion mapping
│   ├── CryptoManager.swift             # X25519 + HKDF + AES-GCM-256 encryption engine
│   ├── StateResendEngine.swift         # Cached-envelope same-seq state retransmission
│   ├── ReplayWindow.swift              # 128-packet sliding bitmap anti-replay filter
│   └── VPadConstants.swift             # Event codes, protocol error codes, bitmasks, ports
├── MacHost/                            # macOS menu-bar host
│   ├── UDPServer.swift                 # UDP 8888 input decryption & duplicate-ACK loop
│   ├── TCPServer.swift                 # TCP 8889 control channel, mapping sync & file receiver
│   ├── USBProxy.swift                  # Native usbmuxd USB tunnel bridge
│   ├── EventInjector.swift             # CGEvent pointer, stylus, keyboard & display wake
│   ├── HostWatchdog.swift              # 500 ms held-state timeout safety release
│   ├── AreaMappingView.swift           # Multi-display topology & interactive tablet mapper
│   ├── ScreenRegionPickerOverlay.swift # Cross-display desktop crosshair region selector
│   ├── GestureMapper.swift             # Custom gesture ID -> key macro / script engine
│   └── AccessibilityManager.swift      # Permission polling & live trust snapshot sync
└── iPadClient/                         # iPadOS client app
    ├── HardwareWorkspaceView.swift     # Liquid Glass Hardware Studio canvas, rail & drawer
    ├── HardwareDesignSystem.swift      # Liquid Glass styling, keycaps & studio tokens
    ├── ExpressKeysStore.swift          # Programmable ExpressKeys & Touch Ring store
    ├── HybridCanvasView.swift          # 240Hz stylus, touch capture & deadzone hatching
    ├── GestureEngine.swift             # Multi-finger & custom sequence gesture recognizer
    ├── UDPClient.swift                 # Zero-drop discrete state & continuous UDP sender
    ├── TCPFileClient.swift             # TCP control stream, target alignment & error codes
    ├── SessionCoordinator.swift        # Connection lifecycle, bidirectional sync & profiles
    ├── WorkspaceSettingsView.swift     # Slide-over Inspector Drawer, profiles & tablet mapper
    └── ActionEditorView.swift          # Custom shortcut & multi-step macro editor
```

---

## 📄 License

VirtualTabletPad is released under the [Mozilla Public License 2.0 (MPL-2.0)](LICENSE).

You are free to use, modify, and distribute this project. Any modifications to existing MPL-licensed source files must remain available under MPL-2.0, while remaining compatible with App Store distribution and independent cross-platform host implementations. Issues and Pull Requests are warmly welcome!
