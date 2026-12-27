//
//  DoubleTapLikeParticleIOS27.swift
//  animation
//
//  Created on 12/27/26.
//
// Instagram style double tap like particle effect
//
// 1. add SetLikePosition Modifier
// 2. declare coordinateSpace
// 3. add addLikeInteraction modifier to the intended content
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
    var rect: CGRect = .zero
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
