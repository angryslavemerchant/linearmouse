// MIT License
// Copyright (c) 2021-2026 LinearMouse

@testable import LinearMouse
import XCTest

final class PointerCustomCurveTests: XCTestCase {
    private let curve = Scheme.Pointer.CustomCurve(enabled: true, sensitivity: 1, acceleration: 0.06, cap: 6)

    /// Values read from Raw Accel with the same settings.
    func testMatchesRawAccel() {
        XCTAssertEqual(curve.sensitivity(atSpeed: 0), 1, accuracy: 0.001)
        XCTAssertEqual(curve.sensitivity(atSpeed: 20), 2.2, accuracy: 0.001)
        XCTAssertEqual(curve.sensitivity(atSpeed: 40), 3.4, accuracy: 0.001)
        XCTAssertEqual(curve.sensitivity(atSpeed: 60), 4.264, accuracy: 0.001)
    }

    /// Evaluates the macOS parameters the way IOHIDFamily does.
    func testSystemCurveProducesSameSensitivityAtAnyResolution() throws {
        for resolution in [193.0, 400, 1000] {
            let parameters = curve.accelerationCurve(resolution: resolution).mapValues { Double($0) / 65_536 }
            let linear = try XCTUnwrap(parameters["HIDAccelGainLinear"])
            let parabolic = try XCTUnwrap(parameters["HIDAccelGainParabolic"])
            let tangent = try XCTUnwrap(parameters["HIDAccelTangentSpeedLinear"])
            for speed in [1.0, 10, 40, 60, 100] {
                let v = speed * 67 / resolution
                let below = min(v, tangent)
                let output = linear * below + pow(parabolic * below, 2)
                    + (linear + 2 * parabolic * parabolic * tangent) * (v - below)
                XCTAssertEqual(output * 96 / 67 / speed, curve.sensitivity(atSpeed: speed), accuracy: 0.01)
            }
        }
    }

    func testOmitsTangentWithoutCap() {
        var uncapped = curve
        uncapped.cap = nil
        XCTAssertNil(uncapped.accelerationCurve(resolution: 400)["HIDAccelTangentSpeedLinear"])
        XCTAssertEqual(uncapped.sensitivity(atSpeed: 100), 7, accuracy: 0.001)
    }

    func testMergeKeepsUnspecifiedValues() throws {
        var pointer = Scheme.Pointer()
        pointer.customCurve = curve
        var override = Scheme.Pointer()
        override.customCurve = .init(enabled: false)
        override.merge(into: &pointer)
        XCTAssertEqual(pointer.customCurve, .init(enabled: false, sensitivity: 1, acceleration: 0.06, cap: 6))

        let decoded = try JSONDecoder().decode(Scheme.Pointer.self, from: JSONEncoder().encode(pointer))
        XCTAssertEqual(decoded.customCurve, pointer.customCurve)
    }
}
