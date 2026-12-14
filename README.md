<p align="center">
  <img src="docs/app-icon.png" width="120" height="120" alt="Tactor Logo" />
</p>

<h1 align="center">Tactor</h1>

<p align="center">
  <strong>Turn your iPad into a precision Apple Pencil graphics tablet &amp; multi-touch trackpad for Mac</strong>
</p>

<p align="center">
  <a href="#key-features">Features</a> •
  <a href="#screenshots">Screenshots</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#connection-modes">Connections</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#system-requirements">Requirements</a> •
  <a href="README_ZH.md">简体中文</a>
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

**Tactor** is an open-source macOS &amp; iPadOS companion suite that turns your iPad into a dedicated **Apple Pencil graphics tablet** and **multi-touch trackpad** for your Mac — without streaming compressed video to your iPad screen.

It pairs a **240 Hz coalesced digitizer pipeline** with native **USB-C (`usbmuxd`)** transport (~1.4–1.8 ms RTT), automatic **Wi-Fi / AWDL Bonjour** discovery, full **Apple Pencil Pro** hardware extensions (squeeze, barrel roll, hover, haptics), bidirectional visual **Area Mapping**, and end-to-end encryption (**Ed25519 + X25519 + HKDF-SHA256 + AES-GCM-256**). See [docs/latency.md](docs/latency.md) for the full latency pipeline breakdown.

<p align="center">
  <img src="docs/ipad-simulator.png" width="58%" alt="Tactor Workspace with ExpressKeys Rail and Active Mapping Bounds" style="border-radius: 8px;" />
  <img src="docs/settings-merged.png" width="39%" alt="6-Category Settings Inspector Anchored Alongside the Workspace" style="border-radius: 8px;" />
</p>

---

## 🌟 Key Features

### 1. 🎨 Apple Pencil &amp; Professional Tablet Engine
* **240 Hz Coalesced Capture &amp; Transient Ink**: Captures sub-frame strokes via `UIEvent.coalescedTouches` with local predictive transient ink (`TransientInkLayer`) so the stylus tip feels immediate on glass.
* **Apple Pencil Pro Hardware Extensions**:
  * **Barrel Roll**: Streams real-time pen barrel orientation (`rollAngle`) to macOS tablet events.
  * **Squeeze &amp; Double-Tap**: Triggers the contextual Radial Tool Palette (`Brush`, `Eraser`, `Picker`, optional `Undo`) or any custom Mac key shortcut, system action, tool switch, or multi-step macro with crisp haptic feedback.
  * **Hover &amp; Tilt**: Continuous hover cursor tracking alongside altitude and azimuth tilt projection.
* **Dedicated Pressure Curve Editor (`PressureCurveSheetView`)**: 256-point cubic Bézier LUT presets (`Natural`, `Soft`, `Hard`, `Custom`) paired with a live **Before vs Current** local stroke comparison pad and optional Mac verification.
* **Stabilization &amp; Palm Rejection**: Configurable 0–100% tremor smoothing and pen-only input mode to ignore accidental palm contact while drawing.

### 2. 🪟 Focused Workspace, Guided Onboarding &amp; Unified Status
* **Quiet Neutral Studio Surfaces (`TactorTheme` &amp; `MacDesignSystem`)**: WCAG 2.2 AA calibrated light, dark, and high-contrast themes that keep the iPad canvas dominant while placing color and emphasis where state changes.
* **Guided First-Launch Flow (`ConnectMacView`)**: Walks first-time users directly through Mac menu-bar QR pairing, USB-C cable connection, or Direct IP options without exposing an empty canvas prematurely.
* **Availability-First Cross-Device Status (`SessionPresentationState`)**: Surfaces a single clear headline and primary recovery action whenever input is blocked or recovering — `Ready`, `Allow control on <Mac>`, `Keyboard mode — Touch & Pencil paused`, `Reconnecting…`, `Host Busy` (`0x05`), or `Pairing Required` (`0x06`).
* **Stable Canvas Geometry**: Opening or collapsing the **ExpressKeys + Touch Ring** rail (left/right dockable), anchoring the 6-category **Settings Inspector** (`Touchpad`, `Pencil`, `Area Mapping`, `Shortcuts & Profiles`, `Connection`, `General`), or toggling the **Software Keyboard** (with its slim modifier &amp; Function Keys accessory bar) preserves the mapped canvas input geometry.

### 3. 📐 Bidirectional Visual Area Mapping &amp; Corner Verification
* **Dedicated Interactive Editors**: Edit active areas seamlessly from either iPad (`AreaMappingEditorView`) or Mac (`AreaMappingView`), including a cross-display desktop crosshair selector (`ScreenRegionPickerOverlay`) on macOS.
* **Multi-Display Scope &amp; Tablet Portion**: Target `All Displays`, `Main Display`, a specific monitor, or a custom pixel sub-region; adjust the iPad sensing region (`100%`, `75%`, `BL 50%`, `BR 50%`, or free corner-handle drag).
* **Force Proportions, Rotation &amp; Handedness**: Lock `1:1` physical aspect ratio (`Force Proportions`) with cropped dead-zone visualization, rotate `0°`/`90°`/`180°`/`270°`, and toggle left-handed inversion.
* **Corner &amp; Center Verification (`MappingCornerPoint`)**: Tap `TL`, `TR`, `Center`, `BL`, or `BR` inside the iPad Area Mapping editor to preview the exact target cursor coordinates on your Mac without clicking documents.

### 4. 🖐️ Virtual Trackpad, Per-App Profiles &amp; Synced Gesture Catalog
* **Native 1–5 Finger Trackpad**: Smooth pointer motion, natural/standard two-finger scroll, secondary click, three-finger drag, and multi-finger system gestures.
* **Dual-Mode Gesture Safety**: Automatically switches between **Full Native Mode** (under iPadOS Guided Access) and **Safe Mode** (edge margins and hot corners that prevent accidental app switching).
* **Per-App Profiles &amp; Domain Overrides (`ProfileOverrideFlags`)**: Automatically follows the frontmost macOS app (`0x09 activeApplication`, seeded from `0x18 runningApps`) while letting each app selectively inherit or override global **Pressure Curve**, **Area Mapping**, **ExpressKeys**, and **Pencil Gestures**.
* **Live Mac Gesture Catalog (`0x17`) &amp; Visual Action Editor (`ActionEditorView`)**: Syncs custom Mac Gesture Map actions (`GestureMapper` key macros, AppleScripts, or shell commands) directly to the iPad picker, and builds custom multi-step macros or multi-finger touch sequences (`GesturePattern`).

### 5. ⚡ Ultra-Low Latency Transport, Zero-Drop Reliability &amp; E2EE
* **USB-C `usbmuxd` &amp; Cable Discovery**: Native USB tunneling (`USBProxy`) and UDP `8899` cable discovery beacon deliver ~1.4–1.8 ms RTT (~9–14 ms glass-to-glass on 120 Hz ProMotion displays) without requiring Wi-Fi.
* **Wi-Fi / AWDL Bonjour &amp; Target Alignment**: Discovers Mac hosts automatically and pins UDP input strictly to the active TCP handshake peer (`resolvedTarget`).
* **Zero-Drop Discrete State Pipeline**: State transitions (`isStateEvent`: stylus down/up, clicks, shortcuts, custom gestures) bypass continuous-stream backpressure, retransmit identical encrypted envelopes (`StateResendEngine`) until acknowledged via `0x50 hostAck`, and pair with a 100 ms state heartbeat + 500 ms `HostWatchdog` so modifiers and clicks never get stuck.
* **End-to-End Authenticated Encryption**: Mutual **Ed25519** identity pinning + ephemeral **X25519** + **HKDF-SHA256** directional keys + **AES-GCM-256** over frozen 28-byte `VPadPacket` payloads with a zero-allocation 128-packet sliding `ReplayWindow`.

### 6. 📁 Encrypted Drag-and-Drop File Transfer
* Send files directly from iPad to Mac over the encrypted TCP control stream with path sanitization (`VPadFileNameSanitizer`), 64 KiB chunks, cancellation (`0x34 fileAbort`), and SHA-256 verification.

---

## ⚖️ How Tactor Compares

Tactor focuses exclusively on **input digitization and gesture control** rather than compressed video display streaming.

| Feature / Solution | Tactor | Apple Sidecar | Universal Control | Astropad Studio | Duet Display |
|---|:---:|:---:|:---:|:---:|:---:|
| **Primary Goal** | Graphics Tablet &amp; Trackpad | Screen Extension | Cursor Sharing | Graphics Tablet | Second Display |
| **Video Stream Overhead** | **None** (Draw directly on Mac display) | High (H.264/HEVC) | None | High (Proprietary video) | High (Virtual display) |
| **Apple Pencil Pro Support** | **Full** (Roll, Squeeze, Hover, Haptics) | Basic pressure/tilt | None (iPad apps only) | Unverified | Basic |
| **Input Protocol &amp; Sampling** | 240 Hz Coalesced UDP (E2EE) | System IPC | System IPC | Proprietary TCP/USB | Proprietary |
| **Round-Trip Latency (USB)** | **~1.4–1.8 ms** (see [docs/latency.md](docs/latency.md)) | ~15–30 ms (video RTT) | ~5–12 ms | Unverified | ~20–40 ms |
| **Custom Curves &amp; Area Mapping** | **Yes** (Bézier LUT + Bidirectional Mapper) | No | No | Yes | Limited |
| **Multi-Touch Trackpad Mode** | **Yes** (1–5 finger gestures + custom sequences) | No | No | No | Limited |
| **License &amp; Privacy** | **Open Source (MPL-2.0)** | Closed source | Closed source | Proprietary Subscription | Proprietary Subscription |

---

## 📸 Screenshots

All iPad captures below were taken on an **iPad Air 11-inch (M2)** at native landscape resolution (`2360 × 1640`) alongside the macOS menu-bar pairing window. The hero images above show the main workspace and the 6-category Settings Inspector.

<table style="width:100%; text-align:center;">
  <tr>
    <td width="50%">
      <img src="docs/ipad-connect.png" alt="First-Launch Connect your Mac Flow" />
      <br /><b>Guided Onboarding · Connect your Mac</b>
    </td>
    <td width="50%">
      <img src="docs/ipad-liquid-radial.png" alt="Pencil Pro Squeeze Radial Palette" />
      <br /><b>Pencil Pro Squeeze Radial Tool Palette</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/area-mapping-editor.png" alt="Bidirectional Area Mapping Editor" />
      <br /><b>Bidirectional Area Mapping &amp; Corner Verification</b>
    </td>
    <td width="50%">
      <img src="docs/pressure-curve-editor.png" alt="Pressure Curve Editor with Local Comparison Pad" />
      <br /><b>Pressure Curve Editor &amp; Local Stroke Preview</b>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/keyboard-layout.png" alt="Software Keyboard Mode with Paused Veil and Accessory Bar" />
      <br /><b>Software Keyboard Mode &amp; Slim Accessory Bar</b>
    </td>
    <td width="50%">
      <img src="docs/function-pad.png" alt="Function Keys and System Controls" />
      <br /><b>Function Keys (F1–F12) &amp; Mac System Controls</b>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/pairing-qr.png" width="340" alt="Mac QR Code Pairing" />
      <br /><b>One-Time Cryptographic QR Pairing via Mac Menu Bar</b>
    </td>
  </tr>
</table>

---

## 📚 Technical Documentation

Deep dive into the wire protocol, security model, latency benchmarks, and compatibility:

- [Protocol Specification (v2)](docs/protocol.md): Complete TCP `8889` / UDP `8888` wire format, 56-byte UDP envelope, 28-byte `VPadPacket` layout, 128-packet sliding window, Windows `InjectSyntheticPointerInput`, Linux `/dev/uinput` guides, and verified test vectors.
- [Latency Benchmark &amp; Pipeline](docs/latency.md): RTT vs. glass-to-glass touch-to-cursor analysis and `Tools/latency-bench` harness (`make latency-bench`).
- [Security Architecture &amp; Threat Model](docs/security.md): Ed25519 + X25519 mutual authentication, QR v2 pairing tokens, 128-packet replay protection, and hardened file transfer.
- [Application Compatibility Matrix](docs/compatibility.md): Target compatibility tracking for Krita, Photoshop, Affinity, Clip Studio Paint, Blender, and more.
- [DriverKit Virtual HID Feasibility](docs/driverkit_feasibility.md): Architectural analysis of `IOUserHIDDevice` vs. `CGEvent` synthetic injection.

---

## 🛠️ System Requirements

| Component | Minimum | Recommended |
|:---|:---|:---|
| **Mac (Host)** | macOS 14.0 (Sonoma) or later | macOS 15+ / Apple Silicon (M Series) |
| **iPad (Client)** | iPadOS 17.5 or later | iPad Pro / iPad Air (Apple Pencil Pro / 240 Hz digitizer) |
| **Stylus** | Apple Pencil (1st/2nd Gen, USB-C) | Apple Pencil Pro (Hover, Squeeze, Barrel Roll, Haptics) |
| **Connection** | Wi-Fi / AWDL local network | Direct USB-C cable (~1.4–1.8 ms RTT) |

---

## 🚀 Quick Start

### 1. Build and Run Mac Host

The project uses [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Swift 6 with strict concurrency (`SWIFT_STRICT_CONCURRENCY: complete`).

```bash
# 1. Clone repository
git clone https://github.com/Lambda-404/Tactor.git
cd Tactor

# 2. Run VPadProtocol and MacHostTests suites
make test

# 3. Generate Xcode project & build MacHost Release bundle
make build

# 4. Launch MacHost (uploads staged in build/tactor_uploads)
make run-dev
```

> **Permissions on first launch**:
> - **Accessibility**: Required to inject pointer, stylus, click, and keyboard `CGEvent`s.
> - **Local Network**: Required for Bonjour host discovery and encrypted LAN/cable links.

### 2. Deploy to iPad

#### Option A: Xcode Deployment (Recommended)
1. Run `make generate` to generate `Tactor.xcodeproj` via XcodeGen.
2. Open `Tactor.xcodeproj` and select the `iPadClient` scheme.
3. In **Signing &amp; Capabilities**, choose your Apple Development Team (free personal accounts supported).
4. Connect your iPad, select it as destination, and press **Run**.

#### Option B: Command Line Deployment
```bash
make generate

UDID=<your-iPad-UDID>
TEAM=<your-Apple-Development-Team-ID>

xcodebuild -project Tactor.xcodeproj -scheme iPadClient -configuration Debug \
  -destination "platform=iOS,id=$UDID" -derivedDataPath /tmp/TactoriPadDevice \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build

xcrun devicectl device install app --device "$UDID" /tmp/TactoriPadDevice/Build/Products/Debug-iphoneos/Tactor.app
xcrun devicectl device process launch --device "$UDID" com.tactor.iPadClient
```

> **Note**: For self-signed builds, navigate to **Settings → General → VPN &amp; Device Management** on your iPad and trust your developer certificate, and enable **Developer Mode** under **Settings → Privacy &amp; Security**.

---

## 🔌 Connection Modes

### 1. USB-C Cable Mode (Recommended, ~1.4–1.8 ms RTT)
1. Connect your Mac and iPad with a data-capable USB-C cable (tap **Trust** if prompted on iPad).
2. On first launch, scan the Mac menu bar **Pair iPad…** QR code (which works over USB-C even without Wi-Fi) or tap **Use USB Cable**.
3. Tactor connects via `usbmuxd` or link-local (`169.254.x.x`) and shows `USB` in the top status capsule.

### 2. Wi-Fi / AWDL &amp; Direct IP Mode
1. Ensure both devices are on the same Wi-Fi network (or use **Direct IP Address** in **Connection Options** / **Settings → Connection**).
2. On your Mac, click the menu bar icon and choose **Pair iPad…**.
3. On your iPad, tap **Scan pairing code** and point the camera at the Mac screen.

---

## 💡 Pro Tip: Guided Access for Seamless Gestures

To prevent iPadOS system edge gestures from interrupting trackpad usage:

1. Open iPad **Settings → Accessibility → Guided Access**, enable it, and enable **Accessibility Shortcut**.
2. Open Tactor and **triple-click the Top / Power button** to start Guided Access.
3. Tactor automatically detects Guided Access and enables **Full Native Mode** — safety edge gutters hide and all 1- to 5-finger gestures run unobstructed.

---

## 🔧 Troubleshooting &amp; FAQ

#### 1. Mac does not respond to Pencil or touch input
- If Accessibility permission is missing, the connected iPad immediately displays an **Allow control on &lt;Mac&gt;** recovery banner with step-by-step instructions (**Show steps**) and a **Check again** action.
- Enable `Tactor` under **System Settings → Privacy &amp; Security → Accessibility**.
- To reset macOS TCC Accessibility permissions cleanly:
  ```bash
  tccutil reset Accessibility com.tactor.MacHost
  ```
- Relaunch `Tactor` on your Mac after re-granting access.

#### 2. USB connection stays disconnected or reports `Host Busy` / `Pairing Required`
- Ensure your USB-C cable supports data transfer (not charge-only) and tap **Trust** on the iPad if prompted.
- **Host Busy (`0x05`)**: Another iPad holds the active exclusive session on the target Mac; disconnect the other client and tap **Retry**.
- **Pairing Required (`0x06`)**: Scan **Pair iPad…** from the Mac menu bar to authorize the iPad's Ed25519 identity key.

#### 3. Wi-Fi discovery fails to find the Mac
- Confirm both devices are on the same subnet/VLAN and that the macOS firewall allows incoming UDP `8888` and TCP `8889` (and UDP `8899` for cable discovery beacons).
- On isolated corporate/campus Wi-Fi networks, switch to **USB Cable** or **Direct IP Address**.

#### 4. Hand tremors or accidental palm touches
- Open **Settings → Pencil**, enable **Pen-only input** (palm rejection), and increase **Stabilization (Tremor Smoothing)**.

---

## 🏗️ Architecture

```text
Tactor/
├── Packages/VPadProtocol/                # Core protocol library (SPM)
│   ├── VPadPacket.swift                  # Frozen 28-byte binary packet (Zero heap allocation)
│   ├── VPadFrames.swift                  # TCP frames, DisplayMetricsPayload, GestureCatalog & RunningApps
│   ├── AreaMapping.swift                 # Screen scope, tablet portion, rotation & CornerPoint math
│   ├── PressureCurve.swift               # 256-point cubic Bézier pressure LUT
│   ├── Profile.swift                     # Per-app profiles & ProfileOverrideFlags
│   ├── Action.swift                      # Unified shortcut, system, tool & macro action model
│   ├── CryptoManager.swift               # X25519 + HKDF + AES-GCM-256 session crypto
│   ├── Handshake.swift                   # Mutually authenticated v2 Ed25519/X25519 handshake
│   ├── IdentityKey.swift                 # Keychain-backed Ed25519 identity keys
│   ├── Pairing.swift                     # PairingPayloadV2 QR URI & single-use PairingTokenManager
│   ├── ReplayWindow.swift                # 128-packet sliding bitmap anti-replay filter
│   ├── StateResendEngine.swift           # Cached-envelope same-seq state retransmission
│   ├── FileReceiver.swift                # Chunked SHA-256 verified file receiver
│   ├── LatencyMetrics.swift              # Percentiles (p50/p95/p99) & RFC 3550 jitter
│   └── VPadConstants.swift               # Event codes, frame types, error codes, bitmasks & ports
├── MacHost/                              # macOS menu-bar host
│   ├── MacHostApp.swift                  # MenuBarExtra host status, menus & pairing/mapping windows
│   ├── MacDesignSystem.swift             # Shared macOS WCAG 2.2 AA palette & surface styling
│   ├── UDPServer.swift                   # UDP 8888 input decryption & duplicate-ACK loop
│   ├── TCPServer.swift                   # TCP 8889 control channel, mapping/catalog sync & uploads
│   ├── USBProxy.swift                    # Native usbmuxd USB tunnel bridge
│   ├── HostBeacon.swift                  # UDP 8899 cable discovery beacon
│   ├── EventInjector.swift               # CGEvent pointer, stylus, keyboard & display wake
│   ├── HostWatchdog.swift                # 500 ms held-state timeout safety release
│   ├── AreaMappingView.swift             # Multi-display topology & interactive tablet mapper
│   ├── ScreenRegionPickerOverlay.swift   # Cross-display desktop crosshair region selector
│   ├── GestureMapper.swift               # Custom gesture ID -> key macro / script engine
│   ├── GestureMapView.swift              # Mac-side Gesture Map editor UI
│   ├── PairingView.swift                 # QR v2 pairing & paired-device approval sheet
│   └── AccessibilityManager.swift        # Permission polling & live trust snapshot sync
├── MacHostTests/                         # MacHost + iPad state machine unit tests
│   ├── DesignSystemTests.swift           # WCAG 2.2 AA contrast verification
│   ├── EventInjectorTests.swift          # CGEvent, area mapping & watchdog tests
│   └── IPadStateMachineTests.swift       # SessionPresentationState, pairing & mapping draft tests
├── iPadClient/                           # iPadOS client app
│   ├── ConnectMacView.swift              # First-launch onboarding, ConnectionOptionsSheet & MacPermissions
│   ├── SessionPresentationState.swift    # Unified cross-device availability & recovery state machine
│   ├── SessionCoordinator.swift          # Connection lifecycle, bidirectional sync & profile dispatch
│   ├── HardwareWorkspaceView.swift       # Focused workspace canvas, ExpressKeys rail, Touch Ring & overlays
│   ├── HybridCanvasView.swift            # 240 Hz stylus, touch capture & dead-zone bounds
│   ├── TransientInkLayer.swift           # Low-latency predictive stroke trail overlay
│   ├── PencilProManager.swift            # Apple Pencil Pro squeeze, double-tap & barrel roll handler
│   ├── GestureEngine.swift               # Multi-finger & custom sequence gesture recognizer
│   ├── WorkspaceSettingsView.swift       # 6-category Settings Inspector, profiles & ExpressKeys editor
│   ├── AreaMappingEditorView.swift       # Dedicated bidirectional Area Mapping & corner-test editor
│   ├── AreaMappingDraftController.swift  # Mapping draft validation & dirty-state controller
│   ├── PressureCurveSheetView.swift      # Dedicated Pressure Curve editor with local stroke preview
│   ├── ActionEditorView.swift            # Custom shortcut, macro & multi-finger gesture pattern editor
│   ├── TouchpadSettingsView.swift        # Touchpad motion curve, presets & gesture bindings
│   ├── TactorTheme.swift                 # Hue-shifted palette & dark/light/high-contrast tokens
│   ├── HardwareDesignSystem.swift        # Keycaps, panels & hardware control tokens
│   ├── UDPClient.swift                   # Zero-drop discrete state & continuous UDP sender
│   ├── TCPFileClient.swift               # TCP control stream, target alignment & file upload client
│   └── QRScannerView.swift               # Camera QR scanner & v2 pairing payload decoder
└── Tools/                                # Developer utilities
    ├── latency-bench/                    # Loopback & live authenticated RTT benchmark CLI
    └── TabletEventInspector/             # macOS tablet CGEvent diagnostic inspector app
```

---

## 📄 License

Tactor is released under the [Mozilla Public License 2.0 (MPL-2.0)](LICENSE).

You are free to use, modify, and distribute this project. Any modifications to existing MPL-licensed source files must remain available under MPL-2.0, while remaining compatible with App Store distribution and independent cross-platform host implementations. Issues and Pull Requests are warmly welcome!
