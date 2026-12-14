# TestFlight & App Store Release Notes (Tactor iPadClient)

This document contains testing instructions, "What to Test" bullet points for external TestFlight testers, and App Store Review notes for the iPadOS client.

---

## 1. TestFlight "What to Test" Notes (Version 1.5.0)

Welcome to the Tactor 1.5.0 beta! This release introduces the redesigned focused workspace, guided Mac onboarding, unified cross-device availability states, dedicated Area Mapping and Pressure Curve editors, per-app profile overrides, and live Mac gesture/app catalog synchronization.

### What to Test:
1. **Onboarding & Unified Connection States**:
   - Launch on an unpaired iPad to verify the **Connect your Mac** flow (`Scan pairing code`, `Use USB Cable`, and `Other connection options`).
   - Verify live state recovery banners when macOS Accessibility permission is disabled (`Allow control on <Mac>`) or when the connection drops (`Reconnecting…`).
2. **Apple Pencil Pro Gestures & Pressure Curve Editor**:
   - **Squeeze**: Squeeze the barrel near the tip. Verify the Radial Palette HUD pops up with crisp haptic feedback (or triggers your configured custom shortcut/tool).
   - **Barrel Roll**: Rotate the pencil while hovering or drawing in supported apps (e.g., Photoshop or Krita). Confirm the brush cursor rotates smoothly.
   - **Double-Tap**: Double tap the side of the pencil to switch tools or trigger custom actions.
   - Open **Settings → Pencil → Open Pressure Curve Editor** and test the local stroke comparison pad alongside presets (`Natural`, `Soft`, `Hard`, `Custom`).
3. **Bidirectional Area Mapping & Corner Test**:
   - Open **Settings → Area Mapping → Edit Area Mapping…** and drag/resize the active iPad sensing region or Mac target display region, toggle **Force Proportions (1:1)**, and test **Corner & Center Verification** (`TL`, `TR`, `Center`, `BL`, `BR`).
4. **USB-C vs. Wi-Fi Connectivity**:
   - Connect via direct USB-C cable and confirm the status capsule displays `USB` with ~1.4–1.8 ms RTT.
   - Disconnect the cable and test wireless Bonjour auto-discovery or QR code pairing.
5. **Multi-Touch Trackpad, Software Keyboard & Guided Access**:
   - Tap **Keyboard** in the top bar and verify the workspace pauses touch/stylus input while keeping the slim modifier & Function Keys accessory bar active above the software keyboard.
   - Triple-click the Top/Power button to enter Guided Access and test 1- to 5-finger native gestures (point, scroll, drag, Mission Control).

Please report any dropped inputs, disconnection issues, or latency regressions via TestFlight feedback!

---

## 2. App Store Review Notes

- **Companion macOS App**: Tactor for iPad requires the open-source companion host app running on macOS Sonoma (14.0) or later. The host binary can be downloaded or compiled from our GitHub repository: `https://github.com/Lambda-404/Tactor`.
- **Local Network Usage**: The app requests Local Network access (`NSLocalNetworkUsageDescription`) solely to discover the companion Mac host via mDNS / Bonjour and establish the encrypted TCP/UDP session.
- **Camera Usage**: The app requests Camera access (`NSCameraUsageDescription`) strictly to scan the one-time pairing QR code displayed on the Mac menu bar. No photos, videos, or facial data are recorded or stored.
- **No Third-Party Tracking**: No telemetry, tracking frameworks, or analytics SDKs are embedded in the app.
