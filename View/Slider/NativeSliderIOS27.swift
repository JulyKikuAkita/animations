//
//  NativeSliderIOS27.swift
//  animation
//
//  Created on 12/3/26.

import SwiftUI

@available(iOS 26.0, *)
struct CustomSlider27Demo: View {
    @State private var value: CGFloat = 0
    var body: some View {
        VStack {
            CustomSlider27(axis: .vertical,
                           size: .init(width: 60, height: 260),
                           value: $value,
                           range: 0 ... 100)
            CustomSlider27(axis: .horizontal,
                           size: .init(width: 260, height: 60),
                           value: $value,
                           range: 0 ... 100)
            Text("\(Int(value))")
        }
        .padding()
    }
}

@available(iOS 26.0, *)
struct CustomSlider27<V: BinaryFloatingPoint>: View where V.Stride: BinaryFloatingPoint {
    var axis: Axis
    var size: CGSize
    var tint: Color = .blue
    @Binding var value: V
    var range: ClosedRange<V>
    var onEditingChanged: (Bool) -> Void = { _ in }
    var body: some View {
        Slider(value: $value, in: range, onEditingChanged: onEditingChanged)
            .sliderThumbVisibility(.hidden)
            // applied customization on top of native slider
            .tint(.blue)
            .opacity(0.05)
            .blendMode(.destinationOut)
            .compositingGroup()
            .contentShape(.capsule)
            // visualEffect's closure is @Sendable. Reading `axis`/`size` directly captures
            // `self` (CustomSlider27<V>), which drags in the non-Sendable `V.Type`.
            // Capturing `[axis, size]` doesn't help either: the nested `Axis` is really
            // CustomSlider27<V>.Axis, so it depends on V too. Capturing a plain CGFloat avoids both.
            .visualEffect { [thickness = axis == .vertical ? size.width : size.height] content, proxy in
                let scale = thickness / proxy.size.height
                return content
                    .scaleEffect(y: scale)
            }
            .frame(
                width: axis == .vertical ? size.height : size.width,
                height: axis == .vertical ? size.width : size.height
            )
            .clipShape(.capsule)
            .contentShape(.capsule)
            .rotationEffect(.init(degrees: axis.rawValue))
            .frame(width: size.width, height: size.height)
            .background(alignment: axis.alignment) {
                let progress = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))

                Rectangle()
                    .fill(tint)
                    .frame(
                        width: axis == .horizontal ? (size.width * progress) : size.width,
                        height: axis == .vertical ? (size.height * progress) : size.height
                    )
            }
            .clipShape(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
    }

    enum Axis: CGFloat {
        case vertical = -90
        case horizontal = 0

        var alignment: Alignment {
            switch self {
            case .vertical: .bottom
            case .horizontal: .leading
            }
        }
    }
}

@available(iOS 26.0, *)
#Preview {
    CustomSlider27Demo()
}
