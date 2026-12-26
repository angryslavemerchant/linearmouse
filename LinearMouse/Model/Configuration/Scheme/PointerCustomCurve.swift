// MIT License
// Copyright (c) 2021-2026 LinearMouse

import Foundation

extension Scheme.Pointer {
    /// A curve whose sensitivity climbs steadily with speed and then levels off,
    /// matching Raw Accel's Linear mode with Gain enabled and an output cap.
    struct CustomCurve: Codable, Equatable {
        static let sensitivityRange: ClosedRange<Decimal> = 0.05 ... 5
        static let accelerationRange: ClosedRange<Decimal> = 0 ... 0.5
        static let capRange: ClosedRange<Decimal> = 1.1 ... 20

        var enabled: Bool?
        /// Multiplies the whole curve.
        var sensitivity: Decimal?
        /// How much sensitivity rises per count/ms.
        var acceleration: Decimal?
        /// The largest gain, before `sensitivity` is applied. `nil` means no cap.
        var cap: Decimal?
    }
}

extension Scheme.Pointer.CustomCurve {
    func merge(into curve: inout Self?) {
        var merged = curve ?? Self()
        merged.enabled = enabled ?? merged.enabled
        merged.sensitivity = sensitivity ?? merged.sensitivity
        merged.acceleration = acceleration ?? merged.acceleration
        merged.cap = cap ?? merged.cap
        curve = merged
    }

    var resolvedSensitivity: Double {
        (sensitivity ?? 1).clamped(to: Self.sensitivityRange).asTruncatedDouble
    }

    var resolvedAcceleration: Double {
        (acceleration ?? 0).clamped(to: Self.accelerationRange).asTruncatedDouble
    }

    var resolvedCap: Double? {
        cap.map { $0.clamped(to: Self.capRange).asTruncatedDouble }
    }

    /// The speed, in counts/ms, at which the cap starts to level the curve off.
    var capSpeed: Double? {
        guard let resolvedCap, resolvedAcceleration > 0 else {
            return nil
        }
        return (resolvedCap - 1) / (2 * resolvedAcceleration)
    }

    /// Pointer distance per count at the given speed in counts/ms.
    func sensitivity(atSpeed speed: Double) -> Double {
        guard let cap = resolvedCap, let capSpeed, speed > capSpeed else {
            return resolvedSensitivity * (1 + resolvedAcceleration * speed)
        }
        let outputAtCap = capSpeed * (1 + resolvedAcceleration * capSpeed)
        return resolvedSensitivity * (outputAtCap + cap * (speed - capSpeed)) / speed
    }

    /// The curve in the form macOS expects.
    ///
    /// macOS computes `v = counts * 67 / resolution` for each report, then
    /// `L * v + (P * v)^2` up to the tangent speed and a straight line after it,
    /// and scales the result by 96 / 67. It ignores time, so this assumes one
    /// report per millisecond (a 1000 Hz polling rate).
    func accelerationCurve(resolution: Double) -> [String: Int] {
        func fixed(_ value: Double) -> Int {
            Int((value * 65_536).rounded())
        }

        let parabolicSquared = resolvedSensitivity * resolvedAcceleration * resolution * resolution / (96 * 67)
        var curve = [
            "HIDAccelIndex": 0,
            "HIDAccelGainLinear": fixed(resolvedSensitivity * resolution / 96),
            "HIDAccelGainParabolic": fixed(parabolicSquared.squareRoot())
        ]
        if let capSpeed {
            curve["HIDAccelTangentSpeedLinear"] = fixed(capSpeed * 67 / resolution)
        }
        return curve
    }
}
