// MIT License
// Copyright (c) 2021-2026 LinearMouse

import Foundation

protocol PointerSettingsTarget: AnyObject {
    var supportsLinearPointerScaling: Bool { get }
    func setDisablePointerAcceleration(_ value: Bool) -> Bool
    func setPointerAcceleration(_ value: Double) -> Bool
    func setPointerSpeed(_ value: Double) -> Bool
    func setCustomCurve(_ curve: Scheme.Pointer.CustomCurve) -> Bool
    func restoreSystemCurve() -> Bool
    func restorePointerAcceleration() -> Bool
    func restorePointerSpeed() -> Bool
}

extension Device: PointerSettingsTarget {}

/// Main-thread state for one device. A failed or partially completed application
/// invalidates the snapshot, including when the next request returns to an older scheme.
final class PointerSchemeApplicationState {
    private(set) var snapshot: Scheme?

    @discardableResult
    func apply(_ scheme: Scheme, to target: PointerSettingsTarget) -> Bool {
        let next = Self.normalizeResolvedScheme(scheme)
        let diff = SchemeDiff(previous: snapshot, current: next)
        guard PointerSchemeApplier.apply(diff, to: target) else {
            invalidate()
            return false
        }
        snapshot = next
        return true
    }

    /// Normalize only after matching and merging, never on raw configuration rules.
    private static func normalizeResolvedScheme(_ resolvedScheme: Scheme) -> Scheme {
        var scheme = resolvedScheme
        scheme.if = nil
        if case .unset = scheme.pointer.speed {
            scheme.pointer.speed = nil
        }
        if case .unset = scheme.pointer.acceleration {
            scheme.pointer.acceleration = nil
        }
        scheme.pointer.disableAcceleration = scheme.pointer.disableAcceleration ?? false
        if scheme.pointer.disableAcceleration == true || scheme.pointer.customCurve?.enabled != true {
            scheme.pointer.customCurve = nil
        }
        return scheme
    }

    func invalidate() {
        snapshot = nil
    }
}

enum PointerSchemeApplier {
    /// Applies changes in dependency order. No hardware reads are used for diffing.
    static func apply(_ diff: SchemeDiff, to device: PointerSettingsTarget) -> Bool {
        let pointer = diff.current.pointer
        let disabled = pointer.disableAcceleration == true
        let modeChanged = diff.changed(\.pointer.disableAcceleration)
        if device.supportsLinearPointerScaling, modeChanged {
            guard device.setDisablePointerAcceleration(disabled) else {
                return false
            }
        }

        let curveChanged = diff.changed(\.pointer.customCurve)
        if let curve = pointer.customCurve {
            guard modeChanged || curveChanged else {
                return true
            }
            // The curve is calculated for the device's own resolution.
            if modeChanged || diff.previous?.pointer.customCurve == nil {
                guard device.restorePointerSpeed() else {
                    return false
                }
            }
            // With a single curve the acceleration value does not affect the
            // feel, but it must be rewritten for the curve to take effect.
            return device.setCustomCurve(curve)
                && device.setPointerAcceleration(Device.fallbackPointerAcceleration)
        }
        if curveChanged {
            guard device.restoreSystemCurve() else {
                return false
            }
        }

        // Speed changes while disabled or using a custom curve are recorded but
        // not applied. Apply speed when leaving either mode even if its value is
        // identical in both snapshots.
        let speedChanged = !disabled && (modeChanged || curveChanged || diff.changed(\.pointer.speed))
        var speedSucceeded = true
        if speedChanged {
            if case let .value(value) = pointer.speed {
                speedSucceeded = device.setPointerSpeed(value.asTruncatedDouble)
            } else {
                speedSucceeded = device.restorePointerSpeed()
            }
        }

        if disabled, !device.supportsLinearPointerScaling {
            return !modeChanged || device.setPointerAcceleration(-1)
        }

        // PointerKit reapplies acceleration when setting resolution. Even when
        // that operation fails, attempt the target acceleration independently.
        var accelerationSucceeded = true
        if modeChanged || curveChanged || speedChanged || diff.changed(\.pointer.acceleration) {
            if case let .value(value) = pointer.acceleration {
                accelerationSucceeded = device.setPointerAcceleration(value.asTruncatedDouble)
            } else {
                accelerationSucceeded = device.restorePointerAcceleration()
            }
        }
        return speedSucceeded && accelerationSucceeded
    }
}
