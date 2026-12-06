//
//  HealthAppIOS27.swift
//  animation
//
//  Created on 12/4/26.
//
//  Learning point
//  ──────────────
//  `TriangleToCircle` morphs a rounded triangle into a circle using
//  only three `addArc` calls. There are no explicit side segments.
//
//  • Straight sides for free: before each `addArc`, Path draws a
//    straight line from the current point to the arc's start point.
//    Those connecting lines are the triangle's sides.
//  • Tangent arcs: an arc's start angle is the incoming edge's
//    direction (previous → current) minus π/2, which is the
//    outward normal. Its end angle is the outgoing edge's direction
//    (current → next) minus π/2. Both terms of each `atan2` must
//    come from the same edge. Mixing them (dy of one edge with dx
//    of another) makes the arcs over-sweep and the sides cross
//    back over the shape, which renders as a heart/notched shape.
//  • Morph: arc centers move toward `rect.mid` and the radius grows
//    to `shortestSide / 2`. Moving all centers toward one point
//    keeps every edge direction, so the angles stay valid and the
//    sides stay tangent. They shrink to zero length at progress 1,
//    leaving a perfect circle.
//  • Corner softness: `min(cornerRadius, shortestSide / 4)` caps
//    the radius, so on a 100pt item `cornerRadius: 30` gets cut to
//    25. Loosen the cap (e.g. `/ 3`) for rounder corners.
//  • Puffy sides: replace the implicit line with `addQuadCurve`,
//    using a control point pushed outward along the edge normal.
//    Keep the bulge small, because the curve isn't tangent to the
//    arcs where they meet.

import SwiftUI

struct Health27OnBoardingDemo: View {
    @State private var trigger: Bool = false
    var body: some View {
        NavigationStack {
            VStack {
                Health27OnBoardingView(trigger: trigger) {
                    OnBoardingItem(symbol: "suit.heart.fill", background: .red)
                    OnBoardingItem(symbol: "bed.double", background: .indigo)
                    OnBoardingItem(symbol: "figure.walk", background: .orange)
                    OnBoardingItem(symbol: "brain.head.profile", background: .cyan)
                    OnBoardingItem(symbol: "ear", background: .green)
                    OnBoardingItem(symbol: "figure", background: .purple)
                    OnBoardingItem(symbol: "apple.logo", background: .blue)
                }

                Button("Trigger") {
                    trigger.toggle()
                }
            }
        }
    }
}

struct OnBoardingItem: Identifiable {
    var id: String = UUID().uuidString
    var symbol: String
    var tint: Color = .white
    var background: Color
}

@resultBuilder
struct OnBoardingBuilder {
    static func buildBlock(
        _ i0: OnBoardingItem, _ i1: OnBoardingItem, _ i2: OnBoardingItem,
        _ i3: OnBoardingItem, _ i4: OnBoardingItem, _ i5: OnBoardingItem,
        _ i6: OnBoardingItem
    ) -> [OnBoardingItem] {
        [i0, i1, i2, i3, i4, i5, i6]
    }
}

struct Health27OnBoardingView: View {
    var trigger: Bool = false
    @OnBoardingBuilder var items: [OnBoardingItem]
    var body: some View {
        KeyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { mainRotation in
            KeyframeAnimator(initialValue: Keyframe(), trigger: trigger) { frame in
                animationView(frame: frame, mainRotation: mainRotation)
            } keyframes: { _ in
                MoveKeyframe(Keyframe())

                SpringKeyframe(
                    Keyframe(shapeProgress: 1, rotation: 360),
                    duration: 1.1,
                    spring: Spring(duration: 1.1, bounce: 0)
                )

                // expansion animation on each item
                for index in 1 ... 8 {
                    SpringKeyframe(
                        Keyframe(shapeProgress: 1, itemProgress: CGFloat(index), rotation: 360),
                        duration: index == 8 ? 0.25 : 0.6,
                        spring: Spring(duration: 0.45, bounce: 0)
                    )
                }

                // Reset animation
                SpringKeyframe(
                    Keyframe(shapeProgress: 0, itemProgress: 8, rotation: 720),
                    duration: 1.2,
                    spring: Spring(duration: 0.8, bounce: 0)
                )
            }
        } keyframes: { _ in
            MoveKeyframe(0)
            LinearKeyframe(360, duration: 6)
        }
        .frame(width: 300, height: 300)
    }

    private func animationView(frame: Keyframe, mainRotation: CGFloat) -> some View {
        ZStack {
            ForEach(items) { item in
                itemView(mainRotation: mainRotation, item: item, frame: frame)
            }
        }
        .compositingGroup()
        .rotationEffect(.degrees(mainRotation))
    }

    private func itemView(mainRotation: CGFloat, item: OnBoardingItem, frame: Keyframe) -> some View {
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        let angle = (360 / CGFloat(items.count)) * CGFloat(index)
        let shapeProgress = frame.shapeProgress
        let indexProgress = 1 - max(1 - abs(frame.itemProgress - CGFloat(index + 1)), 0)

        // customizable properties
        let adjustmentSize: CGFloat = (CGFloat(-index) * 5) * shapeProgress * indexProgress
        // try set adjustmentOffset = 0 to see the new animation
        let adjustmentOffset: CGFloat = (CGFloat(index) * (index % 2 == 0 ? 5 : -5)) * shapeProgress * indexProgress
        let stretchProgress: CGFloat = shapeProgress > 0.5 ? (1 - shapeProgress) : shapeProgress

        let itemSize: CGFloat = 100 - (40 * shapeProgress * indexProgress) + adjustmentSize

        // zIndex elevation
        let isElevated = Int(frame.itemProgress) == index

        return TriangleToCircle(progress: shapeProgress)
            .fill(item.background)
            .frame(width: itemSize, height: itemSize)
            // enhance initial rotation effect w/ stretch effect
            .scaleEffect(x: 1 + (2 * stretchProgress))
            .overlay(alignment: .bottom) {
                Image(systemName: item.symbol)
                    .font(.body)
                    .foregroundStyle(item.tint)
                    // correcting main rotation
                    .rotationEffect(.degrees(-mainRotation))
                    // scaling down smaller items
                    .scaleEffect(min(itemSize / 50, 1))
                    // scaling up for expansion
                    .scaleEffect(1 + (1 - indexProgress))
                    .rotationEffect(.degrees(-angle))
                    .offset(y: -12 * (1 - shapeProgress))
                    .visualEffect { content, proxy in
                        // pushing to center
                        let offset = -(itemSize - proxy.size.height) / 2
                        return content
                            .offset(y: offset * shapeProgress)
                    }
            }
            .compositingGroup()
            .offset(y: -90 * indexProgress)
            .rotationEffect(.degrees(angle))
            .offset(y: adjustmentOffset)
            .rotationEffect(.degrees(frame.rotation))
            .zIndex(isElevated ? 1000 : 1)
    }
}

@Animatable
private struct Keyframe {
    var shapeProgress: CGFloat = 0
    var itemProgress: CGFloat = 0
    var rotation: CGFloat = 0
}

/// Custom shape based on progress from 0 to 1
@Animatable
private struct TriangleToCircle: Shape {
    var progress: CGFloat
    var cornerRadius: CGFloat = 30
    nonisolated func path(in rect: CGRect) -> Path {
        let shortestSide = min(rect.width, rect.height)
        let initialRadius = min(cornerRadius, shortestSide / 4)
        let currentRadius = initialRadius + (shortestSide / 2 - initialRadius) * progress

        let centers = [
            CGPoint(x: rect.minX + initialRadius, y: rect.minY + initialRadius),
            CGPoint(x: rect.maxX - initialRadius, y: rect.minY + initialRadius),
            CGPoint(x: rect.midX, y: rect.maxY - initialRadius),
        ]

        var path = Path()
        for index in 0 ..< 3 {
            let previousCorner = centers[index]
            let currentCorner = centers[(index + 1) % 3]
            let nextCorner = centers[(index + 2) % 3]

            let startAngle = atan2(
                currentCorner.y - previousCorner.y,
                currentCorner.x - previousCorner.x
            ) - .pi / 2

            var endAngle = atan2(
                nextCorner.y - currentCorner.y,
                nextCorner.x - currentCorner.x
            ) - .pi / 2

            if endAngle < startAngle {
                endAngle += 2 * .pi
            }

            let arcCenter = CGPoint(x: currentCorner.x + (rect.midX - currentCorner.x) * progress,
                                    y: currentCorner.y + (rect.midY - currentCorner.y) * progress)
            path.addArc(
                center: arcCenter,
                radius: currentRadius,
                startAngle: .radians(startAngle),
                endAngle: .radians(endAngle),
                clockwise: false
            )
        }
        path.closeSubpath()
        return path
    }
}

#Preview {
    Health27OnBoardingDemo()
}
