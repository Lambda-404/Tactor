import XCTest
@testable import VPadProtocol

final class VPadFramesTests: XCTestCase {
    func testFrameRoundTrip() throws {
        let body = Data("payload".utf8)
        let encoded = VPadFrameCodec.encode(type: .ping, body: body)
        var decoder = VPadFrameDecoder()
        let payloads = try decoder.append(encoded)
        XCTAssertEqual(payloads.count, 1)
        let frame = try VPadFrameCodec.parse(payload: payloads[0])
        XCTAssertEqual(frame.type, .ping)
        XCTAssertEqual(frame.body, body)
        XCTAssertEqual(decoder.bufferedByteCount, 0)
    }

    func testDecoderHandlesPartialAndMultipleFrames() throws {
        let first = VPadFrameCodec.encode(type: .hello, body: Data(repeating: 7, count: 33))
        let second = VPadFrameCodec.encode(type: .ready)
        let combined = first + second

        var decoder = VPadFrameDecoder()
        XCTAssertTrue(try decoder.append(combined.prefix(2)).isEmpty)
        XCTAssertTrue(try decoder.append(combined[2..<10]).isEmpty)
        let payloads = try decoder.append(combined[10...])
        XCTAssertEqual(payloads.count, 2)
        XCTAssertEqual(try VPadFrameCodec.parse(payload: payloads[0]).type, .hello)
        XCTAssertEqual(try VPadFrameCodec.parse(payload: payloads[1]).type, .ready)
    }

    func testDecoderRejectsZeroAndOversizedLengths() {
        var zero = VPadFrameDecoder()
        XCTAssertThrowsError(try zero.append(Data([0, 0, 0, 0]))) { error in
            XCTAssertEqual(error as? VPadFrameError, .invalidLength(0))
        }

        var oversized = VPadFrameDecoder(maxPayloadLength: 16)
        XCTAssertThrowsError(try oversized.append(Data([0, 0, 0, 32]))) { error in
            XCTAssertEqual(error as? VPadFrameError, .invalidLength(32))
        }
    }

    func testParseRejectsUnknownType() {
        XCTAssertThrowsError(try VPadFrameCodec.parse(payload: Data([0xEE]))) { error in
            XCTAssertEqual(error as? VPadFrameError, .unknownType(0xEE))
        }
        XCTAssertThrowsError(try VPadFrameCodec.parse(payload: Data())) { error in
            XCTAssertEqual(error as? VPadFrameError, .malformed)
        }
    }

    func testFileHeaderRoundTrip() throws {
        let header = FileHeaderPayload(fileName: "clip.mov", fileSize: 500_000_000)
        let body = try XCTUnwrap(header.encoded())
        let decoded = try XCTUnwrap(FileHeaderPayload.decode(body))
        XCTAssertEqual(decoded, header)
    }

    func testFileHeaderRejectsInvalidNames() {
        XCTAssertNil(FileHeaderPayload(fileName: "", fileSize: 0).encoded())
        XCTAssertNil(FileHeaderPayload(
            fileName: String(repeating: "a", count: VPadConstants.maxFileNameBytes + 1),
            fileSize: 1
        ).encoded())
        XCTAssertNil(FileHeaderPayload.decode(Data([0, 0])))
    }

    func testFileChunkRoundTripAndLimits() throws {
        let chunk = FileChunkPayload(data: Data(repeating: 0xAB, count: 4096))
        let body = try XCTUnwrap(chunk.encoded())
        XCTAssertEqual(FileChunkPayload.decode(body), chunk)

        let tooLarge = FileChunkPayload(data: Data(repeating: 0, count: VPadConstants.fileChunkSize + 1))
        XCTAssertNil(tooLarge.encoded())
        XCTAssertNil(FileChunkPayload.decode(Data([0, 0, 0, 10, 1, 2])))
    }

    func testTrailerAndStatusRoundTrip() throws {
        let trailer = try XCTUnwrap(FileTrailerPayload.decode(Data(repeating: 0x11, count: 32)))
        XCTAssertEqual(try XCTUnwrap(trailer.encoded()).count, 32)
        XCTAssertNil(FileTrailerPayload.decode(Data(repeating: 0x11, count: 31)))

        let status = FileStatusPayload(status: .checksumMismatch)
        let body = status.encoded()
        XCTAssertEqual(FileStatusPayload.decode(body), status)
        XCTAssertNil(FileStatusPayload.decode(Data([9])))
    }

    func testFileNameSanitization() {
        XCTAssertEqual(VPadFileNameSanitizer.sanitize("notes.txt"), "notes.txt")
        XCTAssertEqual(VPadFileNameSanitizer.sanitize("folder/photo.jpg"), "photo.jpg")
        XCTAssertEqual(VPadFileNameSanitizer.sanitize("sub\\folder\\photo.jpg"), "photo.jpg")
        XCTAssertEqual(VPadFileNameSanitizer.sanitize("a:c.txt"), "a_c.txt")
        XCTAssertNil(VPadFileNameSanitizer.sanitize("../../etc/passwd"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("/etc/passwd"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("\\Windows\\System32"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("C:\\Windows\\System32"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("../photo.jpg"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("folder/../photo.jpg"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("photo\0.jpg"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("notes\r\n.txt"))
        XCTAssertNil(VPadFileNameSanitizer.sanitize(""))
        XCTAssertNil(VPadFileNameSanitizer.sanitize("."))
        XCTAssertNil(VPadFileNameSanitizer.sanitize(".."))
        XCTAssertNil(VPadFileNameSanitizer.sanitize(String(
            repeating: "x",
            count: VPadConstants.maxFileNameBytes + 1
        )))
    }

    func testAreaMappingUpdateFrameRoundTrip() throws {
        let config = AreaMappingConfiguration(
            targetDisplayID: 42,
            customRegion: MappingRegion(x: 10, y: 20, width: 800, height: 600),
            lockAspectRatio: true,
            tabletAspectRatio: 1.6,
            rotation: .rotation90,
            isLeftHanded: true
        )
        let encoded = try JSONEncoder().encode(config)
        let frameData = VPadFrameCodec.encode(type: .areaMappingUpdate, body: encoded)
        let resetData = VPadFrameCodec.encode(type: .areaMappingUpdate, body: Data())

        var decoder = VPadFrameDecoder()
        let payloads = try decoder.append(frameData + resetData)
        XCTAssertEqual(payloads.count, 2)

        let parsedUpdate = try VPadFrameCodec.parse(payload: payloads[0])
        XCTAssertEqual(parsedUpdate.type, .areaMappingUpdate)
        let decodedConfig = try JSONDecoder().decode(AreaMappingConfiguration.self, from: parsedUpdate.body)
        XCTAssertEqual(decodedConfig, config)

        let parsedReset = try VPadFrameCodec.parse(payload: payloads[1])
        XCTAssertEqual(parsedReset.type, .areaMappingUpdate)
        XCTAssertTrue(parsedReset.body.isEmpty)
    }

    func testDisplayMetricsPayloadRoundTripAndLegacyDecode() throws {
        let displays = [
            DisplayDescriptor(
                displayID: 1,
                name: "Built-in Retina Display",
                frame: MappingRegion(x: 0, y: 0, width: 1728, height: 1117),
                isMain: true
            ),
            DisplayDescriptor(
                displayID: 2,
                name: "Studio Display",
                frame: MappingRegion(x: 1728, y: 0, width: 2560, height: 1440),
                isMain: false
            )
        ]
        let payload = DisplayMetricsPayload(
            displayWidth: 2560,
            displayHeight: 1440,
            displayCount: 2,
            effectiveMapping: AreaMappingConfiguration(targetDisplayID: 2, screenScope: .specificDisplay),
            displays: displays,
            isUserOverrideFromMac: true,
            mappingRevision: 42,
            isAccessibilityTrusted: false
        )
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(DisplayMetricsPayload.self, from: data)
        XCTAssertEqual(decoded, payload)

        // Legacy payload missing newly added optional fields must decode safely.
        let legacyJSON = """
        {
          "displayWidth": 1920,
          "displayHeight": 1080,
          "displayCount": 1,
          "effectiveMapping": {
            "mappingMode": "fullArea",
            "lockAspectRatio": false,
            "screenScope": "mainDisplay",
            "tabletAspectRatio": 1.3333333,
            "rotation": 0,
            "isLeftHanded": false
          }
        }
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(DisplayMetricsPayload.self, from: legacyJSON)
        XCTAssertEqual(legacyDecoded.displayWidth, 1920)
        XCTAssertEqual(legacyDecoded.displayHeight, 1080)
        XCTAssertEqual(legacyDecoded.displayCount, 1)
        XCTAssertTrue(legacyDecoded.displays.isEmpty)
        XCTAssertFalse(legacyDecoded.isUserOverrideFromMac)
        XCTAssertEqual(legacyDecoded.mappingRevision, 0)
        XCTAssertTrue(legacyDecoded.isAccessibilityTrusted)
    }

    func testGestureCatalogAndRunningAppsFrameRoundTrip() throws {
        let catalog = GestureCatalogPayload(
            revision: 7,
            updatedAtEpochMs: 1_797_167_819_000,
            actions: [
                GestureCatalogEntry(id: "1", name: "Switch App", summary: "⌘Tab", kind: "keyMacro"),
                GestureCatalogEntry(id: "2", name: "Toggle Dark Mode", summary: "osascript", kind: "runScript")
            ]
        )
        let catalogData = try JSONEncoder().encode(catalog)
        let catalogFrame = VPadFrameCodec.encode(type: .gestureCatalog, body: catalogData)

        let apps = RunningAppsPayload(
            frontmostBundleIdentifier: "com.adobe.Photoshop",
            apps: [
                MacAppDescriptor(bundleIdentifier: "com.adobe.Photoshop", name: "Adobe Photoshop", isActive: true),
                MacAppDescriptor(bundleIdentifier: "com.apple.Finder", name: "Finder", isActive: false)
            ]
        )
        let appsData = try JSONEncoder().encode(apps)
        let appsFrame = VPadFrameCodec.encode(type: .runningApps, body: appsData)

        var decoder = VPadFrameDecoder()
        let payloads = try decoder.append(catalogFrame + appsFrame)
        XCTAssertEqual(payloads.count, 2)

        let parsedCatalog = try VPadFrameCodec.parse(payload: payloads[0])
        XCTAssertEqual(parsedCatalog.type, .gestureCatalog)
        XCTAssertEqual(try JSONDecoder().decode(GestureCatalogPayload.self, from: parsedCatalog.body), catalog)

        let parsedApps = try VPadFrameCodec.parse(payload: payloads[1])
        XCTAssertEqual(parsedApps.type, .runningApps)
        XCTAssertEqual(try JSONDecoder().decode(RunningAppsPayload.self, from: parsedApps.body), apps)
    }
}
