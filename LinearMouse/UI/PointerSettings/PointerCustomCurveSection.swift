// MIT License
// Copyright (c) 2021-2026 LinearMouse

import SwiftUI

struct PointerCustomCurveSection: View {
    @ObservedObject var state: PointerSettingsState

    var body: some View {
        Section {
            Toggle(isOn: $state.pointerCustomCurveEnabled.animation()) {
                withDescription {
                    Text("Custom acceleration curve")
                    Text("Replaces pointer acceleration and speed. Matches Raw Accel's Linear mode at 1000 Hz.")
                }
            }

            if state.pointerCustomCurveEnabled {
                PointerCustomCurveGraph(curve: state.pointerCustomCurve)
                    .frame(height: 150)

                row("Overall speed", $state.pointerCustomCurveSensitivity, Scheme.Pointer.CustomCurve.sensitivityRange)
                row("Climb", $state.pointerCustomCurveAcceleration, Scheme.Pointer.CustomCurve.accelerationRange)
                row("Cap", $state.pointerCustomCurveCap, Scheme.Pointer.CustomCurve.capRange)
            }
        }
        .modifier(SectionViewModifier())
    }

    private func row(
        _ title: LocalizedStringKey,
        _ value: Binding<Double>,
        _ range: ClosedRange<Decimal>
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Slider(
                value: value,
                in: range.lowerBound.asTruncatedDouble ... range.upperBound.asTruncatedDouble
            ) {
                labelWithDescription {
                    Text(title)
                    Text(verbatim: "(\(range.lowerBound)–\(range.upperBound))")
                }
            }
            TextField(String(""), value: value, formatter: state.pointerAccelerationFormatter)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
        }
    }
}

/// Sensitivity against hand speed, from 0 to 60 counts/ms.
struct PointerCustomCurveGraph: View {
    let curve: Scheme.Pointer.CustomCurve

    private static let maxSpeed = 60.0

    private var maxSensitivity: Double {
        max(1, curve.sensitivity(atSpeed: Self.maxSpeed)) * 1.1
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    grid(in: geometry.size)
                        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    line(in: geometry.size)
                        .stroke(Color.accentColor, lineWidth: 2)
                    Text(verbatim: String(format: "%.1f×", maxSensitivity))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(4)
                }
            }
            HStack {
                Text("Slow")
                Spacer()
                Text("Hand speed")
                Spacer()
                Text("Fast")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .accessibility(hidden: true)
    }

    private func grid(in size: CGSize) -> Path {
        Path { path in
            for step in 0 ... 3 {
                let fraction = CGFloat(step) / 3
                path.move(to: CGPoint(x: size.width * fraction, y: 0))
                path.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                path.move(to: CGPoint(x: 0, y: size.height * fraction))
                path.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
            }
        }
    }

    private func line(in size: CGSize) -> Path {
        Path { path in
            path.addLines((0 ... 120).map { step in
                let fraction = Double(step) / 120
                let sensitivity = curve.sensitivity(atSpeed: fraction * Self.maxSpeed)
                return CGPoint(
                    x: size.width * CGFloat(fraction),
                    y: size.height * CGFloat(1 - sensitivity / maxSensitivity)
                )
            })
        }
    }
}
