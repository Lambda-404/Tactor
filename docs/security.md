# Tactor Threat Model & Security Specification

This document defines the security architecture, threat model, trust boundaries, attack vectors, and implemented mitigations in Tactor (**Protocol v2**).

---

## 1. Protected Assets

Tactor controls macOS input devices and facilitates local file transfers from an iPad. Compromising these channels gives an attacker substantial access to the host machine:

1. **System Pointer & Keystroke Injection**:
   - `EventInjector` synthesizes low-level macOS `CGEvent`s (mouse movements, clicks, trackpad scrolls, stylus strokes with pressure/tilt/rotation, keyboard presses, system hotkeys).
   - Arbitrary event injection enables full system control, terminal command execution, or sensitive data access.
2. **AppleScript & Macro Execution**:
   - Custom gesture packets (`0x40`) trigger user-configured AppleScript scripts, executables, and key-macro sequences via `GestureMapper`.
3. **Local File System Integrity**:
   - `FileReceiver` receives chunked files over TCP port `8889` and writes them to disk (`~/Downloads` or `$VPAD_UPLOADS_DIR`, with `TactorUploads` subfolder isolation or staging).
   - Path traversal or unchecked file writing could overwrite system files or install malicious payloads.
4. **User Privacy & Telemetry Confidentiality**:
   - Real-time Apple Pencil strokes, pressure dynamics, handwritten notes, drawings, and virtual keyboard keystrokes transmitted over the network must remain confidential.

---

## 2. Threat Actors & Attack Vectors

### 2.1 Passive LAN Eavesdropper
- **Capabilities**: Captures raw 802.11 Wi-Fi frames or Ethernet traffic on the local subnet.
- **Goal**: Reconstruct user drawings, trackpad interactions, keystrokes, or transferred files.
- **Mitigation**: End-to-end authenticated encryption (E2EE) with AES-GCM-256 for all post-handshake TCP control/file frames and all 56-byte UDP input datagrams.

### 2.2 Active LAN Attacker (Man-In-The-Middle)
- **Capabilities**: Capable of ARP spoofing, mDNS/DNS poisoning, packet injection, dropping, and modifying TCP/UDP streams on the local network.
- **Goal**: Intercept ephemeral key agreement to inject malicious input or intercept sensitive data.
- **Mitigation**: Mutual cryptographic authentication (`VPadHandshake`). Each device maintains a long-term Ed25519 identity key in the Apple Keychain. Ephemeral X25519 handshake transcript hashes (`FullTranscriptHash`) are signed by both peers and verified against pinned/allowlisted Ed25519 keys.

### 2.3 Replay Attacker
- **Capabilities**: Records valid encrypted UDP datagrams or TCP frames transmitted over the network and resends them at a later time.
- **Goal**: Re-inject previous clicks, mouse movements, or keystroke shortcuts.
- **Mitigation**: Directional nonces combined with a zero-allocation 128-packet sliding bitmap (`ReplayWindow`). Packets outside the window or already marked in the bitmap are rejected before injection (while authenticated duplicates of discrete state events still trigger `0x50` `hostAck` re-emission for `StateResendEngine` without re-injecting OS events).

### 2.4 Rogue or Unpaired Device
- **Capabilities**: Any computer or mobile device on the same local subnet capable of reaching TCP port `8889` or UDP port `8888`.
- **Goal**: Connect to `MacHost` without authorization and send spurious input commands.
- **Mitigation**:
  - QR v2 pairing (`vpad://pair?...`) containing the host's Ed25519 identity public key, a 16-byte single-use `PairingTokenManager` token (5-minute TTL), and an expiration timestamp.
  - Interactive approval prompt on `MacHost` (for unpinned pairing attempts) before any new client is persisted in `PersistentDeviceAllowlistStore`.
  - Strict rejection (`ProtocolErrorCode.pairingRequired` = `0x06`, `hostBusy` = `0x05`) of unapproved or concurrent unauthorized connections.

### 2.5 Denial of Service (DoS) / Flooding Attacker
- **Capabilities**: Floods UDP port `8888` with forged 56-byte datagrams.
- **Goal**: Exhaust CPU cycles on `MacHost` by forcing repeated AES-GCM tag verification on the high-priority `com.tactor.network` queue.
- **Mitigation**:
  - Every v2 UDP datagram begins with the 4-byte `sessionID` prefix (`envelope[0..<4]`).
  - `SessionCrypto.openUDPWithOutcome` verifies exact 56-byte length and matches `sessionID` before invoking AES-GCM decryption; non-matching datagrams are dropped immediately.

---

## 3. Trust Boundaries & Scope

### In Scope
- Local Wi-Fi / AWDL communication (Bonjour `_vpad._udp`, `_vpad-tcp._tcp`, and UDP/TCP input & control channels).
- Direct-IP and link-local (`169.254.x.x`) cable connections plus UDP port `8899` cable discovery beacon (`HostBeacon`, carrying discovery port metadata only).
- Raw USB tunneling via `usbmuxd` (`USBProxy`).
- Cryptographic identity generation and persistent storage in the Apple Keychain (`IdentityKey`).
- Authenticated handshake protocol, directional session key derivation, and 56-byte UDP envelope layout.
- Path sanitization (`VPadFileNameSanitizer`), size limits, and SHA-256 integrity checks for received files.

### Out of Scope
- Physical compromise of the unlocked Mac or iPad hardware.
- Malware already running with `root` or `TCC` Accessibility privileges on macOS.
- Compromise of the iOS application sandbox or operating system kernel.

---

## 4. Implemented Security Architecture (Protocol v2)

1. **Persistent Ed25519 Identity Keys (`IdentityKey`)**:
   - Both `MacHost` and `iPadClient` generate long-term `Curve25519.Signing` (Ed25519) keypairs stored in the macOS/iOS Keychain.
2. **Mutually Authenticated Handshake (`VPadHandshake`)**:
   - Client signs `ClientTranscript` (`"VPad-v2-Handshake-Client" || version || Ec_pub || Ic_pub [|| pairingToken]`) in `0x01 hello`.
   - Host verifies client signature and allowlist (or consumes a valid single-use `pairingToken`), derives X25519 shared secret, signs `FullTranscriptHash`, derives directional keys (`"VPad v2 c2s"` / `"VPad v2 s2c"`) via HKDF-SHA256, and encrypts the 4-byte `sessionID` confirmation in `0x02 helloAck`.
   - Client verifies the host's pinned Ed25519 public key and signature before transitioning to `0x03 ready`.
3. **Encrypted UDP Input Channel & Anti-Replay (`CryptoManager`, `ReplayWindow`)**:
   - Fixed 56-byte datagram (`sessionID (4B BE) | seq (8B BE) | ciphertext (28B) | tag (16B)`) using AES-GCM-256 with the 12-byte prefix as nonce.
   - 128-packet sliding bitmap `ReplayWindow` (`bitmap0` + `bitmap1`) prevents replay and tolerates Wi-Fi reordering; sessions signal rekeying at `ReplayWindow.rekeyThreshold` (`UInt64.max - 100_000`) before counter overflow.
4. **Encrypted TCP Control & File Transfer Channel**:
   - After `hello` / `helloAck`, all TCP control frames (`ready`, `activeApplication`, `areaMappingUpdate`, `displayMetrics`, `gestureCatalog`, `runningApps`, `inputPacket`, and file transfer frames) are AES-GCM-256 encrypted via `SessionCrypto.sealTCP` / `openTCP` using implicit directional counters (`tcpClientToHost = 3`, `tcpHostToClient = 4`).
5. **Hardened File Transfer (`VPadFileNameSanitizer`, `FileReceiver`)**:
   - Enforces `VPadFileNameSanitizer` (strips directory prefixes, rejects `..`, `.`, absolute POSIX/Windows paths, null bytes, control characters, and names > 255 UTF-8 bytes), 64 KiB max chunk size (`fileChunkSize`), 8 GiB max file size (`maxFileSize`), `0x34 fileAbort` cancellation cleanup, and mandatory 32-byte SHA-256 verification (`fileTrailer` / `fileStatus`).
6. **Automated Parser & Crypto Verification**:
   - `make test` runs unit tests across malformed/truncated frames, path traversal vectors, tampered signatures, replay windows, and profile/mapping decoding (`VPadProtocolTests` and `MacHostTests`).
