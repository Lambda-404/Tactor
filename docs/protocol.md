# Tactor Protocol Specification (v2)

This specification defines the complete wire format, cryptographic handshake, directional key schedule, inner packet representation, 128-packet anti-replay sliding window, and synthetic pointer injection guidelines for third-party host implementations (Windows `InjectSyntheticPointerInput` and Linux `/dev/uinput`).

---

## 1. Overview & Cryptographic Primitives

| Component | Primitive | Details |
|---|---|---|
| **Identity Authentication** | Ed25519 | Curve25519 signature algorithm (RFC 8032) |
| **Key Agreement** | X25519 ECDH | Curve25519 Diffie-Hellman key exchange (RFC 7748) |
| **Key Derivation** | HKDF-SHA256 | HMAC-based Extract-and-Expand (RFC 5869) |
| **Session Encryption** | AES-GCM-256 | Galois/Counter Mode with 128-bit authentication tag |
| **Integrity & Anti-Replay** | Sliding Window | 128-packet sliding bitmap (`ReplayWindow`) with rekey threshold at `UInt64.max - 100_000` |
| **Service Discovery** | Bonjour / Beacon | `_vpad._udp`, `_vpad-tcp._tcp`, plus UDP `8899` USB cable discovery beacon |
| **Control Channel** | TCP Port `8889` | Handshake, USB `inputPacket` tunnel, display/mapping/profile sync, file transfers |
| **Input Channel** | UDP Port `8888` | 240 Hz low-latency encrypted 56-byte datagrams |

---

## 2. Control Channel Framing & Handshake (TCP 8889)

### 2.1 TCP Frame Layout
Every control frame on TCP port `8889` uses a 4-byte length prefix followed by the payload (`VPadFrameCodec` / `VPadFrameDecoder`):

```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                      Payload Length (32-bit BE)               |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|   Type (8)    |                 Body Payload ...              |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
```

- **Payload Length**: 32-bit unsigned big-endian integer (`1 <= length <= 1_048_576`, i.e., `1 MB` `VPadConstants.maxFramePayload`).
- **Pre-Handshake vs. Post-Handshake Encryption**:
  - `0x01 hello`, `0x02 helloAck`, and pre-handshake `0x07 error` frames are sent in plaintext as `[4B BE length][1B type | body]`.
  - Once `hello` and `helloAck` complete, every subsequent TCP payload (`[1B type | body]`) is encrypted with **AES-GCM-256** (`SessionCrypto.sealTCP` / `openTCP`) using an implicit 12-byte nonce (`direction (4B BE) || counter (8B BE)` where `tcpClientToHost = 3`, `tcpHostToClient = 4`), producing `[4B BE length][ciphertext || 16B AES-GCM tag]`.

#### Frame Types (`FrameType`)
| Type | Name | Direction | Payload Description |
|---|---|---|---|
| `0x01` | `hello` | Client $\to$ Host | Handshake initiation (129B base + optional 16B `pairingToken` + UTF-8 `deviceName`) |
| `0x02` | `helloAck` | Host $\to$ Client | Handshake reply: ephemeral pubkey, identity pubkey, signature, encrypted confirmation (149B) |
| `0x03` | `ready` | Host $\to$ Client | Session ready notification; signals client to begin input |
| `0x04` | `ping` | Bidirectional | Keepalive / RTT measurement ping (8B BE timestamp) |
| `0x05` | `pong` | Bidirectional | Keepalive pong response echoing the 8B timestamp |
| `0x06` | `stats` | Bidirectional | Transport statistics payload (JSON) |
| `0x07` | `error` | Host $\to$ Client | 1B `ProtocolErrorCode` (`0x01`..`0x06`) + optional UTF-8 diagnostic message |
| `0x08` | `inputPacket` | Client $\to$ Host | USB `usbmuxd` tunnel: one raw 28B `VPadPacket`, encrypted by the TCP session |
| `0x09` | `activeApplication` | Host $\to$ Client | Frontmost macOS application bundle ID string (UTF-8) for per-app profile switching |
| `0x0A` | `areaMappingUpdate` | Client $\to$ Host | JSON-encoded `AreaMappingConfiguration` (or empty body to restore host base mapping) |
| `0x16` | `displayMetrics` | Host $\to$ Client | JSON-encoded `DisplayMetricsPayload` (`displayWidth`, `displayHeight`, `displayCount`, `effectiveMapping`, `displays`, `isUserOverrideFromMac`, `mappingRevision`, `isAccessibilityTrusted`) |
| `0x17` | `gestureCatalog` | Host $\to$ Client | JSON-encoded `GestureCatalogPayload` of Mac Gesture Map action IDs and labels |
| `0x18` | `runningApps` | Host $\to$ Client | JSON-encoded `RunningAppsPayload` of active macOS GUI applications |
| `0x30` | `fileHeader` | Client $\to$ Host | File transfer header: 2B BE name length, UTF-8 filename ($\le 255$B), 8B BE file size ($\le 8$ GiB) |
| `0x31` | `fileChunk` | Client $\to$ Host | 4B BE chunk length + binary slice (up to `65,536` bytes per chunk) |
| `0x32` | `fileTrailer` | Client $\to$ Host | 32B SHA-256 checksum verifying uploaded file |
| `0x33` | `fileStatus` | Host $\to$ Client | 1B `FileStatus` (`0x00` success, `0x01` checksumMismatch, `0x02` diskError, `0x03` cancelled) |
| `0x34` | `fileAbort` | Client $\to$ Host | Explicit file transfer cancellation notification |

#### Protocol Error Codes (`0x07 error`)
| Code | Name | Meaning |
|---|---|---|
| `0x01` | `unsupportedVersion` | Protocol version mismatch |
| `0x02` | `malformedFrame` | Invalid or truncated handshake/control frame |
| `0x03` | `cancelled` | User or client cancelled handshake/pairing |
| `0x04` | `internalError` | Host cryptographic or internal state error |
| `0x05` | `hostBusy` | Another iPad holds the active exclusive session |
| `0x06` | `pairingRequired` | Client key is not allowlisted and no valid pairing token was presented |

---

### 2.2 Handshake Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant Client as Client (iPad / Stylus)
    participant Host as Host (Mac / Windows / Linux)

    Note over Client,Host: 1. TCP Connection Established (port 8889)
    Client->>Host: Frame 0x01: hello (129B base [+ 16B pairingToken + deviceName])
    Note over Host: 1. Verify Client Ed25519 signature over ClientTranscript<br/>2. Validate Client Identity Key against allowlist (or consume pairingToken)<br/>3. Compute S = X25519(Host_ephem_priv, Client_ephem_pub)<br/>4. Compute TranscriptHash = SHA256(FullTranscript)<br/>5. Derive c2sKey, s2cKey via HKDF-SHA256<br/>6. Derive ConfirmationNonce = SHA256("VPad-v2-Confirmation-Nonce" || TranscriptHash)[0..11]<br/>7. Encrypt 4B BE sessionID with s2cKey + ConfirmationNonce
    Host->>Client: Frame 0x02: helloAck (149 bytes)
    Note over Client: 1. Verify Host Identity Key against pinned fingerprint<br/>2. Compute S = X25519(Client_ephem_priv, Host_ephem_pub)<br/>3. Compute TranscriptHash = SHA256(FullTranscript)<br/>4. Verify Host Ed25519 signature over TranscriptHash<br/>5. Derive c2sKey, s2cKey via HKDF-SHA256<br/>6. Decrypt confirmation payload to extract sessionID
    Host->>Client: Frame 0x03: ready (encrypted)
    Note over Client,Host: Mutual authentication complete; encrypted UDP 8888 / TCP 8889 active
```

---

### 2.3 Handshake Payloads, Key Derivation & QR Pairing URI

#### Client Hello (`hello`, type = `0x01`, 129+ bytes)
```
[ 0 ]        : Version (0x02)
[ 1..32 ]    : Client Ephemeral Public Key Ec_pub (32 bytes, X25519)
[ 33..64 ]   : Client Identity Public Key Ic_pub (32 bytes, Ed25519)
[ 65..128 ]  : Signature (64 bytes, Ed25519 signature by Ic over ClientTranscript)
[ 129..144 ] : Optional Pairing Token (16 bytes, single-use token from QR v2)
[ 145.. ]    : Optional Device Name (UTF-8 string, present when pairing token is sent)
```
Where `ClientTranscript` is:
```
ClientTranscript = "VPad-v2-Handshake-Client" (24 bytes ASCII)
                 || Version (1 byte: 0x02)
                 || Ec_pub (32 bytes)
                 || Ic_pub (32 bytes)
                 [|| pairingToken (16 bytes, if present)]
```

#### Host Hello ACK (`helloAck`, type = `0x02`, 149 bytes)
```
[ 0 ]        : Version (0x02)
[ 1..32 ]    : Host Ephemeral Public Key Es_pub (32 bytes, X25519)
[ 33..64 ]   : Host Identity Public Key Is_pub (32 bytes, Ed25519)
[ 65..128 ]  : Signature (64 bytes, Ed25519 signature by Is over FullTranscriptHash)
[ 129..148 ] : Encrypted Confirmation (20 bytes: 4B BE sessionID ciphertext + 16B AES-GCM tag)
```
Where `FullTranscript` is:
```
FullTranscript = "VPad-v2-Transcript" (18 bytes ASCII)
               || Version (1 byte: 0x02)
               || Ec_pub (32 bytes)
               || Ic_pub (32 bytes)
               || Es_pub (32 bytes)
               || Is_pub (32 bytes)
Total = 147 bytes

FullTranscriptHash = SHA256(FullTranscript) (32 bytes)
```

#### Directional HKDF-SHA256 Derivation
```
SharedSecret S = X25519(PrivKey, PubKey) (32 bytes)

PRK = HKDF-Extract(salt = FullTranscriptHash, IKM = S)

clientToHostKey = HKDF-Expand(PRK, info = "VPad v2 c2s", length = 32)
hostToClientKey = HKDF-Expand(PRK, info = "VPad v2 s2c", length = 32)

ConfirmationNonce = SHA256("VPad-v2-Confirmation-Nonce" || FullTranscriptHash)[0..11] (12 bytes)
```

#### Pairing QR Code URI (`PairingPayloadV2`)
The macOS pairing window encodes a single-use pairing URL (`expiresIn = 300s`):
```text
vpad://pair?v=2&host=<ip-or-usb>&name=<mac-name>&tcp=8889&udp=8888&key=<base64-ed25519-pub>&tok=<base64-16B-token>&exp=<unix-epoch>
```

---

## 3. UDP Low-Latency Input Channel (UDP 8888)

### 3.1 56-Byte UDP Datagram Wire Format
Every v2 datagram transmitted over UDP port `8888` is an authenticated, encrypted envelope exactly **56 bytes** in size (`CryptoManager.sealPacketV2` / `openPacketV2`):

```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                      Session ID (32-bit BE)                   |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                                                               |
+                   Sequence Number (64-bit BE)                 +
|                                                               |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                                                               |
+                     Ciphertext (28 bytes)                     +
|               (Encrypted Inner VPadPacket Body)               |
+                                                               +
|                                                               |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                                                               |
+                  AES-GCM Auth Tag (16 bytes)                  +
|                                                               |
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
```

| Field | Offset | Size | Format | Description |
|---|---|---|---|---|
| `sessionID` | 0 | 4B | UInt32 BE | Active session ID established during handshake |
| `sequence` | 4 | 8B | UInt64 BE | Monotonically increasing sequence number per sender |
| `ciphertext` | 12 | 28B | Bytes | AES-GCM-256 ciphertext of the inner 28-byte `VPadPacket` body |
| `tag` | 40 | 16B | Bytes | AES-GCM authentication tag |

#### AEAD Parameters
- **Key**: `clientToHostKey` (for Client $\to$ Host) or `hostToClientKey` (for Host $\to$ Client).
- **Nonce** (12 bytes): `envelope[0..<12]`, i.e., `sessionID (4B BE) || sequence (8B BE)`.
- **Additional Authenticated Data (AAD)**: Empty (none); `sessionID` and `sequence` are integrity-bound directly via the AES-GCM nonce.

---

### 3.2 Inner 28-Byte `VPadPacket` Representation
When decrypted, the inner payload represents a single frozen `VPadPacket` struct, exactly **28 bytes** with C layout:

```c
#pragma pack(push, 1)
typedef struct {
    uint8_t  type;        /* EventType enum */
    uint8_t  phase;       /* Gesture phase: began=0, moved=1, ended=2, cancelled=3 (or heartbeat bitmask) */
    uint16_t modifiers;   /* ModifierMask bitmask, customGesture ID, or ping ID (little-endian) */
    float    x;           /* Normalized X [0.0..1.0], delta X, systemAction, or timestamp low bits (IEEE 754 LE) */
    float    y;           /* Normalized Y [0.0..1.0], delta Y, or timestamp high bits (IEEE 754 LE) */
    float    pressure;    /* Tip pressure [0.0..1.0], button sentinel (1=left, 2=right), or host ts low (IEEE 754 LE) */
    float    tiltX;       /* Tilt along X [-1.0..1.0], or host ts high (IEEE 754 LE) */
    float    tiltY;       /* Tilt along Y [-1.0..1.0] (IEEE 754 LE) */
    float    rollAngle;   /* Barrel roll [-pi..pi] or virtual keyCode (IEEE 754 LE) */
} VPadPacket;
#pragma pack(pop)
```

#### Event Types (`EventType`)
| Value | Constant | `isStateEvent` | Description |
|---|---|:---:|---|
| `0x01` | `trackpadMove` | No | Trackpad relative pointer delta (`x`, `y`) |
| `0x02` | `trackpadScroll` | No | 2D scroll delta (`x`, `y`) |
| `0x03` | `trackpadClick` | `began`/`ended`/`cancelled` | Primary/secondary click (`pressure` sentinel: `1.0` = left, `2.0` = right) |
| `0x10` | `stylusStroke` | `began`/`ended`/`cancelled` | Stylus digitizer contact stroke (`x`, `y`, `pressure`, `tiltX`, `tiltY`, `rollAngle`) |
| `0x11` | `stylusHover` | No | Stylus hover motion (`x`, `y`, `tiltX`, `tiltY`, `rollAngle`) |
| `0x12` | `stylusProximity` | Yes | Stylus proximity enter (`phase=0`) / exit (`phase=2`) |
| `0x13` | `stylusSqueeze` | Yes | Apple Pencil Pro barrel squeeze gesture |
| `0x14` | `stylusDoubleTap` | Yes | Apple Pencil 2 / Pro double-tap gesture |
| `0x20` | `keyShortcut` | Yes | Discrete key shortcut (`rollAngle` carries macOS `keyCode`, `modifiers` bitmask) |
| `0x21` | `keyboardPress` | Yes | Key down/up (`phase` `0`=began, `2`=ended; `rollAngle` carries macOS `keyCode`) |
| `0x22` | `systemAction` | Yes | System action enum (`0`..`12` in `x`) |
| `0x40` | `customGesture` | Yes | Multi-finger custom gesture ID in `modifiers` |
| `0x50` | `hostAck` | No | Host $\to$ Client cumulative ACK (`seq` packed in `x`/`y` bit patterns) |
| `0x51` | `ping` | No | RTT probe (`x`/`y` = 64-bit client timestamp, `modifiers` = probe ID) |
| `0x52` | `pong` | No | RTT echo (`x`/`y` = client timestamp, `pressure`/`tiltX` = host receipt timestamp) |
| `0x53` | `heartbeat` | No | Client state reconciliation heartbeat (100 ms; `phase` bits: penDown/inProximity/buttons) |

#### Modifier Bitmask (`ModifierMask`)
```
Bit 0 (0x0001) : Command / Meta
Bit 1 (0x0002) : Shift
Bit 2 (0x0004) : Option / Alt
Bit 3 (0x0008) : Control
Bit 4 (0x0010) : Space (trackpad pan / Space key)
```

---

### 3.3 128-Packet Anti-Replay Sliding Window (`ReplayWindow`)
Hosts maintain a zero-allocation 128-bit sliding bitmap (`bitmap0` + `bitmap1`) to prevent replay attacks while tolerating minor UDP reordering:
- Let $S_{\text{max}}$ be the highest valid sequence number accepted so far.
- If $\text{seq} > S_{\text{max}}$:
  - Advance the 128-bit window by $\text{seq} - S_{\text{max}}$ bits.
  - Mark bit 0 (`highestSeq`), set $S_{\text{max}} \leftarrow \text{seq}$, and accept.
- If $\text{seq} \le S_{\text{max}}$:
  - If $S_{\text{max}} - \text{seq} \ge 128$: drop as stale (`.duplicate`).
  - If the corresponding bit in `bitmap0` (diff $0..63$) or `bitmap1` (diff $64..127$) is already set: classify as `.duplicate` without re-injecting the OS event.
  - Otherwise: mark the bit and accept.
- When $\text{seq} \ge \text{UInt64.max} - 100\_000$, `SessionCrypto.isNearRekeyThreshold` signals that the session should rotate keys before sequence overflow.

---

### 3.4 Reliability, Heartbeats & Inactivity Watchdog
1. **Zero-Drop Discrete State Delivery (`StateResendEngine`)**: Discrete transitions (`isStateEvent == true`) bypass continuous-stream backpressure drops and cache their exact encrypted 56-byte envelope for same-`seq` retransmission until acknowledged by `0x50 hostAck`.
2. **Duplicate-ACK Protection**: If an incoming datagram passes AES-GCM authentication and is classified `.duplicate` for a discrete state event, `MacHost` re-emits `0x50 hostAck` without re-injecting the event into macOS, preventing dropped ACKs from causing duplicate shortcut or gesture triggers.
3. **Periodic State Heartbeat**: Client transmits `0x53 heartbeat` every 100 ms when connected, packing active stylus contact, proximity, button bitmask, and held modifiers.
4. **Host Watchdog (`HostWatchdog`)**: If no valid packet arrives within **500 ms** while mouse buttons, stylus tip contact, or modifier keys are held, the host automatically synthesizes release events to eliminate stuck clicks or modifiers.

---

## 4. Platform Implementation Guidelines

### 4.1 Windows Host Implementation (`InjectSyntheticPointerInput`)

On Windows 8, 10, and 11, high-fidelity pen input with pressure, tilt, and barrel rotation should be injected via `User32.dll`'s `InjectSyntheticPointerInput` API rather than legacy `SendInput` or `mouse_event`.

#### 1. Initialization
```c
#include <windows.h>

HSYNTHETICPOINTERDEVICE g_penDevice = NULL;

BOOL InitVirtualPen(void) {
    g_penDevice = CreateSyntheticPointerDevice(
        PT_PEN,
        1, /* max simultaneous contacts */
        POINTER_FEEDBACK_DEFAULT
    );
    return (g_penDevice != NULL);
}
```

#### 2. Mapping & Injection
```c
void InjectPenEvent(const VPadPacket* pkt, int screenWidth, int screenHeight) {
    POINTER_TYPE_INFO info;
    ZeroMemory(&info, sizeof(info));
    info.type = PT_PEN;

    POINTER_INFO* pi = &info.penInfo.pointerInfo;
    pi->pointerType = PT_PEN;
    pi->pointerId = 1;
    pi->ptPixelLocation.x = (LONG)(pkt->x * (float)screenWidth);
    pi->ptPixelLocation.y = (LONG)(pkt->y * (float)screenHeight);

    /* Flags & Contact State */
    if (pkt->type == 0x10 && pkt->phase == 0) { // stylusStroke began
        pi->pointerFlags = POINTER_FLAG_INCONTACT | POINTER_FLAG_FIRSTBUTTON | POINTER_FLAG_DOWN;
    } else if (pkt->type == 0x10 && (pkt->phase == 2 || pkt->phase == 3)) { // stylusStroke ended/cancelled
        pi->pointerFlags = POINTER_FLAG_UP;
    } else if (pkt->type == 0x10 && pkt->phase == 1) { // stylusStroke moved
        pi->pointerFlags = POINTER_FLAG_INCONTACT | POINTER_FLAG_FIRSTBUTTON | POINTER_FLAG_UPDATE;
    } else if (pkt->type == 0x11) { // stylusHover
        pi->pointerFlags = POINTER_FLAG_INRANGE | POINTER_FLAG_UPDATE;
    } else if (pkt->type == 0x12) { // stylusProximity (phase 0=enter, 2=exit)
        pi->pointerFlags = (pkt->phase == 0) ? POINTER_FLAG_INRANGE : POINTER_FLAG_UPDATE;
    }

    /* Pen Specific Attributes */
    info.penInfo.penFlags = PEN_FLAG_NONE;
    info.penInfo.penMask = PEN_MASK_PRESSURE | PEN_MASK_TILT_X | PEN_MASK_TILT_Y | PEN_MASK_ROTATION;
    info.penInfo.pressure = (UINT32)(pkt->pressure * 1024.0f); // 0 .. 1024 range
    info.penInfo.tiltX = (INT32)(pkt->tiltX * (180.0f / 3.14159265f)); // -90 .. +90 degrees
    info.penInfo.tiltY = (INT32)(pkt->tiltY * (180.0f / 3.14159265f)); // -90 .. +90 degrees
    info.penInfo.rotation = (UINT32)(pkt->rollAngle * (180.0f / 3.14159265f)); // 0 .. 359 degrees

    InjectSyntheticPointerInput(g_penDevice, &info, 1);
}
```

---

### 4.2 Linux Host Implementation (`/dev/uinput`)

On Linux, virtual graphics tablet injection is performed via the kernel `uinput` subsystem, which allows creating an emulated Wacom-compatible digitizer device recognizable by Libinput, Wayland compositors (Mutter, KWin, Sway), and X11.

#### 1. Device Setup
```c
#include <linux/uinput.h>
#include <fcntl.h>
#include <unistd.h>

int SetupVirtualTablet(void) {
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) return -1;

    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOOL_PEN);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(fd, UI_SET_KEYBIT, BTN_STYLUS);
    ioctl(fd, UI_SET_KEYBIT, BTN_STYLUS2);

    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    ioctl(fd, UI_SET_ABSBIT, ABS_X);
    ioctl(fd, UI_SET_ABSBIT, ABS_Y);
    ioctl(fd, UI_SET_ABSBIT, ABS_PRESSURE);
    ioctl(fd, UI_SET_ABSBIT, ABS_TILT_X);
    ioctl(fd, UI_SET_ABSBIT, ABS_TILT_Y);

    struct uinput_setup usetup;
    memset(&usetup, 0, sizeof(usetup));
    usetup.id.bustype = BUS_VIRTUAL;
    usetup.id.vendor  = 0x056a; /* Wacom vendor ID */
    usetup.id.product = 0x0357; /* Wacom device ID */
    strcpy(usetup.name, "Tactor Pen Digitizer");

    ioctl(fd, UI_DEV_SETUP, &usetup);
    ioctl(fd, UI_DEV_CREATE);
    return fd;
}
```

#### 2. Event Emitting
```c
void EmitEvent(int fd, uint16_t type, uint16_t code, int32_t val) {
    struct input_event ie;
    memset(&ie, 0, sizeof(ie));
    ie.type = type;
    ie.code = code;
    ie.value = val;
    write(fd, &ie, sizeof(ie));
}

void InjectLinuxPenEvent(int fd, const VPadPacket* pkt, int maxCoordX, int maxCoordY) {
    EmitEvent(fd, EV_ABS, ABS_X, (int32_t)(pkt->x * maxCoordX));
    EmitEvent(fd, EV_ABS, ABS_Y, (int32_t)(pkt->y * maxCoordY));
    EmitEvent(fd, EV_ABS, ABS_PRESSURE, (int32_t)(pkt->pressure * 8192.0f));
    EmitEvent(fd, EV_ABS, ABS_TILT_X, (int32_t)(pkt->tiltX * (180.0f / 3.14159265f)));
    EmitEvent(fd, EV_ABS, ABS_TILT_Y, (int32_t)(pkt->tiltY * (180.0f / 3.14159265f)));

    if (pkt->type == 0x10 && pkt->phase == 0) { // stylusStroke began
        EmitEvent(fd, EV_KEY, BTN_TOUCH, 1);
        EmitEvent(fd, EV_KEY, BTN_TOOL_PEN, 1);
    } else if (pkt->type == 0x10 && (pkt->phase == 2 || pkt->phase == 3)) { // stylusStroke ended/cancelled
        EmitEvent(fd, EV_KEY, BTN_TOUCH, 0);
    } else if (pkt->type == 0x12 && pkt->phase == 0) { // stylusProximity enter
        EmitEvent(fd, EV_KEY, BTN_TOOL_PEN, 1);
    } else if (pkt->type == 0x12 && pkt->phase == 2) { // stylusProximity exit
        EmitEvent(fd, EV_KEY, BTN_TOOL_PEN, 0);
        EmitEvent(fd, EV_KEY, BTN_TOUCH, 0);
    }

    EmitEvent(fd, EV_SYN, SYN_REPORT, 0);
}
```

---

## 5. Test Vectors

The following deterministic test vectors (verified against Apple `CryptoKit` and `VPadProtocol`) allow third-party implementations to verify their cryptographic engine, handshake derivation, and `VPadPacket` layout.

### 5.1 X25519 Ephemeral Key Agreement
- **Client Ephemeral Private Key** (32 bytes hex):
  `000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f`
- **Client Ephemeral Public Key** (32 bytes hex):
  `8f40c5adb68f25624ae5b214ea767a6ec94d829d3d7b5e1ad1ba6f3e2138285f`
- **Host Ephemeral Private Key** (32 bytes hex):
  `202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f`
- **Host Ephemeral Public Key** (32 bytes hex):
  `358072d6365880d1aeea329adf9121383851ed21a28e3b75e965d0d2cd166254`
- **Shared Secret $S = \text{X25519}(E_{\text{priv}}, E_{\text{pub}})$** (32 bytes hex):
  `9663aa1da97e848a914a436d04163dfbb89178f107f1b5b77ed3854203382854`

### 5.2 HKDF-SHA256 Derivation
Given `FullTranscriptHash` = `0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20`:
- **PRK** (32 bytes hex):
  `e95f1b578f52d19cecc9759eb46bc97e39aa2c0f0a424ea0bf389e1c98158cdf`
- **Client-to-Host Key (`c2sKey`)** (32 bytes hex):
  `972553d74418dbf963dfc24b9191c69ce18402bbeeb75a777b5e624a719f0e49`
- **Host-to-Client Key (`s2cKey`)** (32 bytes hex):
  `ac20c1482f99ac31ca09734c28c6b6d664c2613ba89176cbb83e04847e931728`

### 5.3 28-Byte `VPadPacket` Binary Layout
Sample `stylusStroke` (`began`) at $x = 0.5, y = 0.5, \text{pressure} = 0.85$:
- `type`: `0x10` (`stylusStroke`)
- `phase`: `0x00` (`began`)
- `modifiers`: `0x0000`
- `x`: Float32 `0.5` (`00 00 00 3f`)
- `y`: Float32 `0.5` (`00 00 00 3f`)
- `pressure`: Float32 `0.85` (`9a 99 59 3f`)
- `tiltX`: Float32 `0.0` (`00 00 00 00`)
- `tiltY`: Float32 `0.0` (`00 00 00 00`)
- `rollAngle`: Float32 `0.0` (`00 00 00 00`)

Raw packet bytes (28 bytes hex):
```text
10 00 00 00 00 00 00 3f 00 00 00 3f 9a 99 59 3f 00 00 00 00 00 00 00 00 00 00 00 00
```
