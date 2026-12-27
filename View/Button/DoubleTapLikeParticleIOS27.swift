//
//  DoubleTapLikeParticleIOS27.swift
//  animation
//
//  Created on 12/27/26.
//
// Instagram style double tap like particle effect
//
// Learning points for this demo
// ─────────────────────────────────────────────────────────────────────────
// Double tap anywhere on the content → a heart pops up at the finger, then
// flies into the like button and shrinks to the button's size. Rapid taps
// spawn several independent hearts ("particles").
//
// Usage (3 steps):
// 1. `.setLikePosition($likePosition, space:)` on the like button
//    → records where the hearts should fly to.
// 2. `.coordinateSpace(.named(...))` on a common ancestor
//    → gives the button frame and the tap point a shared origin.
// 3. `.addLikeInteraction(likePosition, space:)` on the tappable content
//    → installs the double tap gesture and the heart overlay.
//
// 1. One coordinate space for three measurements
//    - Button frame: `onGeometryChange` + `frame(in: space)`.
//    - Tap point: `CustomTapGesture` (Gesture/TapGesture.swift) converts the
//      UIKit location with `context.converter.convert(globalPoint:to:)`.
//    - Heart drawing: the overlay is drawn in the content's own frame.
//    These only line up because the overlay's top-leading corner IS the
//    origin of the named space (the space is applied directly around the
//    content). Put padding/other views between them and hearts land off target.
//
// 2. One KeyframeAnimator per tap
//    Every tap appends a `TapPoint` to an array; `ForEach` creates a separate
//    `KeyframeAnimator` for it, so overlapping hearts animate independently.
//    The point is inserted with `trigger = false` and flipped to `true` in a
//    `Task` — the animator only runs when `trigger` *changes* after it exists.
//    After the animation duration the point is removed (looked up by id,
//    because earlier points may have been removed and shifted indices).
//
// 3. Keyframe timeline (total 0.7s — must match the `Task.sleep` duration)
//    MoveKeyframe   0.0s  jump to start: scale 0, rotated 55°
//    SpringKeyframe 0.3s  pop: scale 1.5, tilt -35°, rise 100pt
//    CubicKeyframe  0.4s  fly: scale → button size, rotation/offset → 0,
//                         resetProgress 0 → 1
//
// 4. `resetProgress` as a lerp between two points
//    position = tap * (1 - p) + destination * p
//    Keyframing a single 0...1 value and deriving the position from it keeps
//    the destination live (reads `position.rect` every frame) instead of
//    baking a fixed CGSize into the keyframes.
//
// 5. `@Animatable` macro (iOS 26+)
//    KeyframeAnimator needs an `Animatable` value. The macro synthesizes
//    `animatableData` for every stored property, replacing the hand-written
//    `AnimatablePair` boilerplate.
//
// 6. Callback contract: `action(animationCompleted:)`
//    `false` fires on tap (start), `true` fires when the heart lands. The demo
//    uses this to fill the like button only after the heart reaches it.
//    `extendEffectLifeTime` delays removal so the heart lingers on the button.
@preconcurrency import SwiftUI

/// Double tap on the image to show the animation
struct LikeParticleEffectDemo: View {
    @State private var isLiked: Bool = false
    @State private var showLike: Bool = false
    @State private var likePosition: LikeParticlePosition = .init()
    var body: some View {
        Image(.fox)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) {
                controlsView()
            }
            .contentShape(.rect)
            .addLikeInteraction(likePosition, space: .named("PLAYER")) { animationCompleted in
                if !isLiked {
                    isLiked = true
                }
                if !showLike {
                    showLike = animationCompleted
                }
            }
            .background {
                Rectangle()
                    .fill(.black)
                    .ignoresSafeArea()
            }
            .coordinateSpace(.named("PLAYER"))
    }

    @ContentBuilder
    private func controlsView() -> some View {
        VStack(spacing: 30) {
            Button {
                isLiked.toggle()
                showLike.toggle()
            } label: {
                Image(systemName: showLike ? "suit.heart.fill" : "suit.heart")
                    .font(.title2)
                    .foregroundStyle(showLike ? .red : Color.white)
            }
            .setLikePosition($likePosition, space: .named("PLAYER"))

            let icons = ["message", "arrow.2.squarepath", "paperplane", "bookmark", "text.line.2.summary"]

            ForEach(icons, id: \.self) { icon in
                Button {} label: {
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(Color.white)
                }
            }
        }
        .padding(20)
    }
}

struct LikeParticlePosition {
    /// Like button frame in the shared named coordinate space.
    var rect: CGRect = .zero
    /// Extra seconds the heart stays on screen after landing.
    var extendEffectLifeTime: CGFloat = 0
}

extension View {
    @ContentBuilder
    func addLikeInteraction(
        _ to: LikeParticlePosition,
        space: CoordinateSpaceProtocol,
        action: @escaping (_ animationCompleted: Bool) -> Void
    ) -> some View {
        modifier(
            LikeParticleEffectModifier(
                space: space,
                position: to,
                action: action
            )
        )
    }

    @ContentBuilder
    func setLikePosition(
        _ value: Binding<LikeParticlePosition>,
        space: CoordinateSpaceProtocol
    ) -> some View {
        onGeometryChange(for: CGRect.self) {
            $0.frame(in: space.coordinateSpace)
        } action: { newValue in
            value.wrappedValue.rect = newValue
        }
    }
}

private struct LikeParticleEffectModifier: ViewModifier {
    var space: CoordinateSpaceProtocol
    var position: LikeParticlePosition
    var action: (_ animationCompleted: Bool) -> Void
    /// View Properties
    @State private var tapPoints: [TapPoint] = []
    func body(content: Content) -> some View {
        content
            .gesture(
                CustomTapGesture(space: space) { point in
                    action(false)
                    let id = UUID().uuidString
                    tapPoints.append(.init(id: id, value: point))

                    // Deferred so the KeyframeAnimator is created with trigger == false first;
                    // flipping it in the same update would give the animator no change to react to.
                    Task {
                        guard let index = tapPoints.firstIndex(where: { $0.id == id }) else { return }
                        tapPoints[index].trigger = true
                        // Removing tap point and updating callback with true value as the animation completed
                        try? await Task.sleep(for: .seconds(0.7 + position.extendEffectLifeTime))
                        action(true)
                        tapPoints.removeAll(where: { $0.id == id })
                    }
                }
            ).overlay {
                // Hearts must not swallow taps meant for the content or its buttons.
                animationView()
                    .allowsHitTesting(false)
            }
    }

    @ContentBuilder
    private func animationView() -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(tapPoints) { point in
                KeyframeAnimator(initialValue: Animator(), trigger: point.trigger) { animator in
                    let resetProgress = animator.resetProgress
                    // -40 = half of the 80pt heart frame, so the heart is centered on the
                    // point (the ZStack lays out from top-leading).
                    let destinationPosition = CGSize(
                        width: position.rect.midX - 40,
                        height: position.rect.midY - 40
                    )
                    .applying(.init(scaleX: resetProgress, y: resetProgress))

                    let tapPosition = CGSize(
                        width: point.value.x - 40, height: point.value.y - 40
                    )
                    .applying(.init(scaleX: 1 - resetProgress, y: 1 - resetProgress))

                    Image(systemName: "suit.heart.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(.red.gradient)
                        .frame(width: 80, height: 80)
                        .scaleEffect(animator.scale)
                        .rotationEffect(animator.rotation)
                        .offset(animator.offset)
                        .offset(
                            x: tapPosition.width + destinationPosition.width,
                            y: tapPosition.height + destinationPosition.height
                        )
                } keyframes: { _ in
                    MoveKeyframe(Animator())

                    SpringKeyframe(Animator(
                        rotation: .degrees(-35),
                        scale: 1.5,
                        offset: .init(width: 0, height: -100)
                    ), duration: 0.3, spring: .snappy)

                    // Shrink the 80pt heart to match the like button's size.
                    let fitScale: CGFloat = min(position.rect.width / 80, position.rect.height / 80)
                    CubicKeyframe(Animator(
                        rotation: .degrees(0),
                        scale: fitScale,
                        resetProgress: 1
                    ), duration: 0.4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    struct TapPoint: Identifiable {
        var id: String = UUID().uuidString
        var value: CGPoint
        var trigger: Bool = false
    }

    @Animatable
    struct Animator {
        var rotation: Angle = .degrees(55)
        var scale: CGFloat = 0
        var offset: CGSize = .zero
        var resetProgress: CGFloat = 0
    }
}

#Preview {
    LikeParticleEffectDemo()
}
