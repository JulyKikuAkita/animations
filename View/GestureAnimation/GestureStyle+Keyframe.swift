//
//  GestureStyle+Keyframe.swift
//  animation
//
//  Created on 12/22/26.
import SwiftUI

struct GestureConfig {
    var iconSize: CGFloat = 70
    var iconTint: Color = .primary
    var touchTint: Color = .gray.opacity(0.18)
    var touchRingTint: Color = .gray.opacity(0.6)
    var distance: CGFloat = 100
}

struct GestureTutorialDemo: View {
    var config: GestureConfig = .init()
    var style: GestureStyle
    var body: some View {
        let fontSize = config.iconSize
        let rotation: Angle = .degrees(style.isTapStyle ? 10 : style.isVertical ? -15 : 35)
        KeyframeAnimator(initialValue: Animator(), repeating: true) { animator in
            let movementOffset = animator.offsetProgress * distance

            Image(systemName: "pawprint.fill")
                .font(.system(size: fontSize))
                .foregroundStyle(config.iconTint)
                .rotationEffect(rotation)
                .offset(
                    x: style.isVertical ? 0 : movementOffset,
                    y: style.isVertical ? movementOffset : 0
                )
                .background(alignment: .topLeading) {
                    let touchSize: CGFloat = fontSize * 0.66
                    let progress: CGFloat = animator.offsetProgress - animator.resetProgress
                    let frameSize: CGFloat = touchSize + abs(distance * progress)
                    let isVertical = style.isVertical
                    let appliedAdjustmentOffset = style.appliedAdjustmentOffset
                    let adjustmentOffset: CGFloat = appliedAdjustmentOffset ? (-distance * progress) : 0

                    Capsule()
                        .fill(config.touchTint)
                        .overlay {
                            Capsule()
                                .stroke(config.touchRingTint, lineWidth: 1.5)
                                .frame(width: touchSize, height: touchSize)
                                .scaleEffect(1 - (animator.touchProgress * 0.2))
                        }
                        .frame(
                            width: isVertical ? touchSize : frameSize,
                            height: isVertical ? frameSize : touchSize
                        )
                        .opacity(animator.touchProgress)
                        .offset(
                            x: touchSize * (isVertical ? 0.6 : 0.7) * sin(rotation.radians),
                            y: -touchSize * 0.225
                        )
                        .offset(
                            x: isVertical ? 0 : adjustmentOffset,
                            y: isVertical ? adjustmentOffset : 0
                        )
                        .offset(
                            x: style.isVertical ? 0 : movementOffset,
                            y: style.isVertical ? movementOffset : 0
                        )
                }
                // create button pressed effect using scale
                .compositingGroup()
                .scaleEffect(1 - (animator.touchProgress * 0.1))

        } keyframes: { _ in
            MoveKeyframe(Animator())
            let tapStyle = style == .tap
            let longPressStyle = style == .longPress

            keyframe(Animator(touchProgress: 1), duration: 0.5,
                     delay: longPressStyle ? 0.6 : tapStyle ? nil : 0.1)

            // builder won't compile if use `if !style.isTapStyle` syntax, so we use if/else here
            if style.isTapStyle {
            } else {
                keyframe(Animator(offsetProgress: 1, touchProgress: 1), duration: 0.35, delay: 0.1)

                keyframe(Animator(
                    offsetProgress: 1,
                    resetProgress: 1,
                    touchProgress: 1
                ), duration: 0.35)

                keyframe(Animator(offsetProgress: 1, resetProgress: 1), duration: 0.5, delay: 0.35)
            }
            keyframe(Animator(), duration: 0.5, delay: 0.5)
        }
    }

    @KeyframeTrackContentBuilder<Animator>
    private func keyframe(_ animator: Animator, duration: CGFloat, delay: CGFloat? = nil) -> some
    KeyframeTrackContent<Animator> {
        if let delay {
            SpringKeyframe(animator, duration: duration)
            LinearKeyframe(animator, duration: delay)
        } else {
            SpringKeyframe(animator, duration: duration)
        }
    }

    private var distance: CGFloat {
        switch style {
        case .leading: -config.distance
        case .trailing: config.distance
        case .top: -config.distance
        case .bottom: config.distance
        default: 0
        }
    }
}

@Animatable
private struct Animator {
    var offsetProgress: CGFloat = 0
    var resetProgress: CGFloat = 0
    var touchProgress: CGFloat = 0
}

enum GestureStyle {
    case leading
    case trailing
    case top
    case bottom

    case tap
    case longPress

    var alignment: Alignment {
        switch self {
        case .leading: .leading
        case .trailing: .trailing
        case .top: .top
        case .bottom: .bottom
        default: .center
        }
    }

    var isVertical: Bool {
        self == .top || self == .bottom
    }

    var isTapStyle: Bool {
        self == .tap || self == .longPress
    }

    var appliedAdjustmentOffset: Bool {
        self == .trailing || self == .bottom
    }
}

#Preview {
    GestureTutorialDemo(style: .tap)
}
