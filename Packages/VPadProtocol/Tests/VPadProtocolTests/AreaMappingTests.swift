import XCTest
import CoreGraphics
@testable import VPadProtocol

final class AreaMappingTests: XCTestCase {

    func testIdentityMappingOnSingleDisplay() {
        let config = AreaMappingConfiguration()
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)

        let topLeft = config.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(topLeft.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(topLeft.y, 0.0, accuracy: 0.5)

        let bottomRight = config.map(normalizedX: 1.0, normalizedY: 1.0, displayBounds: display)
        XCTAssertEqual(bottomRight.x, 1919.0, accuracy: 0.5)
        XCTAssertEqual(bottomRight.y, 1079.0, accuracy: 0.5)

        let center = config.map(normalizedX: 0.5, normalizedY: 0.5, displayBounds: display)
        XCTAssertEqual(center.x, 959.5, accuracy: 0.5)
        XCTAssertEqual(center.y, 539.5, accuracy: 0.5)
    }

    func testMultipleDisplaysMapping() {
        let config = AreaMappingConfiguration()

        // Display 2 to the right
        let rightDisplay = CGRect(x: 1920, y: 0, width: 2560, height: 1440)
        let rightPoint = config.map(normalizedX: 0.5, normalizedY: 0.5, displayBounds: rightDisplay)
        XCTAssertEqual(rightPoint.x, 1920.0 + 1279.5, accuracy: 0.5)
        XCTAssertEqual(rightPoint.y, 719.5, accuracy: 0.5)

        // Display 3 to the left (negative coordinates)
        let leftDisplay = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let leftOrigin = config.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: leftDisplay)
        XCTAssertEqual(leftOrigin.x, -1920.0, accuracy: 0.5)
        XCTAssertEqual(leftOrigin.y, 0.0, accuracy: 0.5)

        let leftMax = config.map(normalizedX: 1.0, normalizedY: 1.0, displayBounds: leftDisplay)
        XCTAssertEqual(leftMax.x, -1.0, accuracy: 0.5)
        XCTAssertEqual(leftMax.y, 1079.0, accuracy: 0.5)
    }

    func testRotationMath() {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 1000)

        // 90 degrees clockwise
        let cfg90 = AreaMappingConfiguration(rotation: .rotation90)
        // (0,0) in 90 deg -> rotX = 1 - 0 = 1, rotY = 0 -> maps to (999, 0)
        let p90 = cfg90.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(p90.x, 999.0, accuracy: 0.5)
        XCTAssertEqual(p90.y, 0.0, accuracy: 0.5)

        // 180 degrees
        let cfg180 = AreaMappingConfiguration(rotation: .rotation180)
        // (0,0) -> rotX = 1, rotY = 1 -> maps to (999, 999)
        let p180 = cfg180.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(p180.x, 999.0, accuracy: 0.5)
        XCTAssertEqual(p180.y, 999.0, accuracy: 0.5)

        // 270 degrees
        let cfg270 = AreaMappingConfiguration(rotation: .rotation270)
        // (0,0) -> rotX = 0, rotY = 1 -> maps to (0, 999)
        let p270 = cfg270.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(p270.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(p270.y, 999.0, accuracy: 0.5)
    }

    func testLeftHandedMode() {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let cfg = AreaMappingConfiguration(isLeftHanded: true)

        let p = cfg.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(p.x, 999.0, accuracy: 0.5)
        XCTAssertEqual(p.y, 999.0, accuracy: 0.5)
    }

    func testForceProportionsCropsTabletDeadZoneScreenWider() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080) // 16:9 = 1.777...
        let cfg = AreaMappingConfiguration(lockAspectRatio: true, tabletAspectRatio: 4.0 / 3.0) // 1.333...

        // Screen (16:9) is wider than tablet (4:3): keep full width, crop top & bottom symmetrically.
        // activeHeight = (4/3) / (16/9) = 0.75 -> y in [0.125, 0.875]
        let activeRect = cfg.activeTabletRect(for: display)
        XCTAssertEqual(activeRect.origin.x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(activeRect.origin.y, 0.125, accuracy: 0.0001)
        XCTAssertEqual(activeRect.width, 1.0, accuracy: 0.0001)
        XCTAssertEqual(activeRect.height, 0.75, accuracy: 0.0001)

        // Top & bottom edges of active region hit top & bottom of screen; dead zone clamps cleanly.
        let activeTopLeft = cfg.map(normalizedX: 0.0, normalizedY: 0.125, displayBounds: display)
        XCTAssertEqual(activeTopLeft.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(activeTopLeft.y, 0.0, accuracy: 0.5)

        let deadTopLeft = cfg.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(deadTopLeft.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(deadTopLeft.y, 0.0, accuracy: 0.5)

        let activeBottomRight = cfg.map(normalizedX: 1.0, normalizedY: 0.875, displayBounds: display)
        XCTAssertEqual(activeBottomRight.x, 1919.0, accuracy: 0.5)
        XCTAssertEqual(activeBottomRight.y, 1079.0, accuracy: 0.5)

        // Verify 1:1 physical circle preservation: equal physical dx & dy on tablet produce equal pixel dX & dY.
        let p0 = cfg.map(normalizedX: 0.5, normalizedY: 0.5, displayBounds: display)
        let px = cfg.map(normalizedX: 0.5 + 0.1, normalizedY: 0.5, displayBounds: display)
        let py = cfg.map(normalizedX: 0.5, normalizedY: 0.5 + 0.1 * (4.0 / 3.0), displayBounds: display)
        let screenDeltaX = abs(px.x - p0.x)
        let screenDeltaY = abs(py.y - p0.y)
        XCTAssertEqual(screenDeltaX, screenDeltaY, accuracy: 1.0)
    }

    func testForceProportionsCropsTabletDeadZoneTabletWider() {
        let display = CGRect(x: 0, y: 0, width: 1200, height: 900) // 4:3 = 1.333...
        let cfg = AreaMappingConfiguration(
            tabletAspectRatio: 16.0 / 9.0,
            mappingMode: .forceProportions
        )

        // Tablet (16:9) is wider than screen (4:3): keep full height, crop left & right symmetrically.
        // activeWidth = (4/3) / (16/9) = 0.75 -> x in [0.125, 0.875]
        let activeRect = cfg.activeTabletRect(for: display)
        XCTAssertEqual(activeRect.origin.x, 0.125, accuracy: 0.0001)
        XCTAssertEqual(activeRect.origin.y, 0.0, accuracy: 0.0001)
        XCTAssertEqual(activeRect.width, 0.75, accuracy: 0.0001)
        XCTAssertEqual(activeRect.height, 1.0, accuracy: 0.0001)

        let activeOrigin = cfg.map(normalizedX: 0.125, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(activeOrigin.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(activeOrigin.y, 0.0, accuracy: 0.5)

        let activeEnd = cfg.map(normalizedX: 0.875, normalizedY: 1.0, displayBounds: display)
        XCTAssertEqual(activeEnd.x, 1199.0, accuracy: 0.5)
        XCTAssertEqual(activeEnd.y, 899.0, accuracy: 0.5)
    }

    func testTabletPortionSubRegionMapping() {
        let display = CGRect(x: 0, y: 0, width: 2000, height: 1000)
        let portion = MappingRegion.centered(scale: 0.5) // x: 0.25..0.75, y: 0.25..0.75
        let cfg = AreaMappingConfiguration(
            mappingMode: .fullArea,
            screenScope: .allDisplays,
            tabletPortion: portion
        )

        let origin = cfg.map(normalizedX: 0.25, normalizedY: 0.25, displayBounds: display)
        XCTAssertEqual(origin.x, 0.0, accuracy: 0.5)
        XCTAssertEqual(origin.y, 0.0, accuracy: 0.5)

        let end = cfg.map(normalizedX: 0.75, normalizedY: 0.75, displayBounds: display)
        XCTAssertEqual(end.x, 1999.0, accuracy: 0.5)
        XCTAssertEqual(end.y, 999.0, accuracy: 0.5)
    }

    func testCustomSubregionMapping() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let custom = MappingRegion(x: 100, y: 100, width: 800, height: 600)
        let cfg = AreaMappingConfiguration(customRegion: custom)

        let origin = cfg.map(normalizedX: 0.0, normalizedY: 0.0, displayBounds: display)
        XCTAssertEqual(origin.x, 100.0, accuracy: 0.5)
        XCTAssertEqual(origin.y, 100.0, accuracy: 0.5)

        let end = cfg.map(normalizedX: 1.0, normalizedY: 1.0, displayBounds: display)
        XCTAssertEqual(end.x, 899.0, accuracy: 0.5)
        XCTAssertEqual(end.y, 699.0, accuracy: 0.5)
    }

    func testCodableRoundTripAndLegacyDecode() throws {
        let original = AreaMappingConfiguration(
            targetDisplayID: 12345,
            customRegion: MappingRegion(x: 50, y: 60, width: 700, height: 800),
            lockAspectRatio: true,
            tabletAspectRatio: 1.43,
            rotation: .rotation90,
            isLeftHanded: true,
            mappingMode: .forceProportions,
            screenScope: .specificDisplay,
            tabletPortion: MappingRegion(x: 0.1, y: 0.2, width: 0.7, height: 0.6)
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(AreaMappingConfiguration.self, from: data)
        XCTAssertEqual(original, decoded)

        let legacyJSON = """
        {
          "targetDisplayID": 99,
          "lockAspectRatio": true,
          "tabletAspectRatio": 1.6,
          "rotation": 180,
          "isLeftHanded": false
        }
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(AreaMappingConfiguration.self, from: legacyJSON)
        XCTAssertEqual(legacyDecoded.mappingMode, .forceProportions)
        XCTAssertEqual(legacyDecoded.screenScope, .specificDisplay)
        XCTAssertEqual(legacyDecoded.targetDisplayID, 99)
    }
}
