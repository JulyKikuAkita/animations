//
//  ResizableViewWidgetStyle.swift
//  animation
//
//  Created on 1/1/27.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A home-screen-widget style resizable card: in edit mode the card wiggles,
//  a glass corner handle appears, and dragging it resizes the card, which then
//  snaps to the nearest of a few preset sizes.
//
//  1. SIZE = BASE + OFFSET. `contentSize` is `initialSize + extraSize`. Only the
//     offset is state, so "back to the initial size" is just `extraSize = .zero`,
//     and the content closure receives the live size to lay itself out.
//
//  2. UIKIT PAN VIA `UIGestureRecognizerRepresentable` (iOS 18+). A UIKit pan
//     gives `translation` and `velocity` per state change. `translation` is
//     cumulative since `.began`, so the size at `.began` is snapshotted in
//     `lastExtraSize` and each `.changed` is `snapshot + translation`.
//
//  3. RUBBER-BAND PAST THE LIMITS. `elastic` clamps to the smallest/largest
//     target, then adds back `e * x / (|x| + e)` of the overshoot `x`. That term
//     grows almost 1:1 at first and approaches `e` (20pt) asymptotically, so
//     dragging past the limits resists instead of stopping dead.
//
//  4. VELOCITY-PROJECTED SNAPPING. On release, the size is projected forward by
//     `velocity / 10` (roughly where the finger would be ~0.1s later) and the
//     nearest target to that projected size wins. A quick flick can pick a
//     target the finger never reached. `initialSize` is appended to the targets
//     so the card can always return to where it started.
//
//  5. LAYER ORDER MATTERS. `.compositingGroup()` flattens content + blur + clip
//     + handle overlay into one layer *before* the wiggle, so everything rotates
//     together as one piece.
//
//  6. SCOPED ANIMATION. `.animation(_:body:)` (iOS 17+) animates only the
//     modifiers inside its closure (the handle's opacity), unlike
//     `.animation(_:value:)`, which animates every change in the subtree above it.
//
//  7. STRICT CONCURRENCY + GENERICS. The `keyframeAnimator` content closure is
//     nonisolated. Inside a generic view its parameter's type contains the
//     generic `Content`, so the closure captures `Content.Type`, which is not
//     Sendable → warning. Constraining `Content: SendableMetatype` only moves the
//     warning to callers (`some View` isn't one). Hosting the animator in a
//     non-generic `ViewModifier` (`WiggleEffect`) removes the capture entirely.
//
//  8. `nonisolated` SHAPE PATH. The target uses default `MainActor` isolation,
//     but `Shape.path(in:)` is a nonisolated requirement, so `DragShape` marks it
//     `nonisolated` to satisfy the protocol.
//
//  Caveat: every non-`.began`/`.changed` state (`.ended`, `.cancelled`,
//  `.failed`) goes through the snap branch, so a cancelled drag also snaps and
//  fires `onEnd`.

import SwiftUI

@available(iOS 26.0, *)
struct WidgetStyleResizableDemo: View {
    /// View Properties
    @State private var isEditing: Bool = false
    var body: some View {
        NavigationStack {
            VStack {
                HStack(spacing: 0) {
                    ResizableWidgetStyleView(isEditing: isEditing) { _ in
                        VStack(alignment: .leading, spacing: 10) {
                            artWork()
                            details()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(20)
                        .background(.pink.gradient)
                    }

                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)

                Button("Start Editing") {
                    isEditing.toggle()
                }
            }
            .padding(15)
            .navigationTitle("Resizable View")
            .navigationSubtitle("Widget - Style")
            .toolbarTitleDisplayMode(.inline)
        }
    }

    /// dummy view
    private func artWork() -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(.fill)
            .frame(width: 100, height: 100)
    }

    private func details() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Resident Evil 2")
                    .fontWeight(.medium)

                Text("Capcom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)

            Button {} label: {
                Label("Play", systemImage: "play.fill")
                    .padding(.horizontal, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.25))
        }
        .foregroundStyle(.white)
    }
}

struct ResizeConfig {
    var initialSize: CGSize
    /// Snap targets besides `initialSize`; their min/max also bound the elastic drag.
    var sizeTargets: [CGSize]
    var cornerRadius: CGFloat

    static var widget: Self {
        .init(initialSize: .init(width: 220, height: 235),
              sizeTargets: [
                  .init(width: 360, height: 410),
                  .init(width: 350, height: 235),
              ],
              cornerRadius: 30)
    }
}

@available(iOS 26.0, *)
struct ResizableWidgetStyleView<Content: View>: View {
    var config: ResizeConfig = .widget
    var isEditing: Bool
    @ContentBuilder var content: (_ contentSize: CGSize) -> Content
    var onChange: (_ size: CGSize) -> Void = { _ in }
    var onEnd: (_ endSize: CGSize) -> Void = { _ in }
    /// View Properties
    @State private var isDragging: Bool = false
    @State private var extraSize: CGSize = .zero
    /// `extraSize` at `.began`; nil when no drag is in progress.
    @State private var lastExtraSize: CGSize? = nil
    var body: some View {
        content(contentSize)
            // The card's own buttons must not react while the user is resizing it.
            .allowsHitTesting(!isEditing)
            .frame(width: contentSize.width, height: contentSize.height)
            .blur(radius: isDragging ? 5 : 0)
            .clipShape(.rect(cornerRadius: config.cornerRadius))
            .overlay(alignment: .bottomTrailing) {
                Rectangle()
                    .foregroundStyle(.clear)
                    .glassEffect(
                        .regular,
                        in: DragShape(cornerRadius: 20, lineWidth: 15)
                    )
                    .frame(width: 25, height: 25)
                    // The stroked bracket is thin; make the whole 25x25 square grabbable.
                    .contentShape(.rect)
                    .gesture(ResizeGesture(handle: handle(_:)))
                    .scaleEffect(isDragging ? 1.2 : 1)
                    .animation(.easeInOut(duration: 0.2)) {
                        $0.opacity(isEditing ? 1 : 0)
                    }
            }
            .animation(.easeInOut(duration: 0.16), value: isDragging)
            .compositingGroup()
            .modifier(WiggleEffect(isEditing: isEditing))
    }

    private func handle(_ gesture: UIPanGestureRecognizer) {
        let state = gesture.state
        let translation = gesture.translation(in: gesture.view)
        let velocity = gesture.velocity(in: gesture.view)

        let initialSize = config.initialSize
        let targets = config.sizeTargets + [initialSize]

        if state == .began {
            isDragging = true
            lastExtraSize = extraSize
        } else if state == .changed {
            guard let lastExtraSize else { return }

            let width = initialSize.width + lastExtraSize.width + translation.x
            let height = initialSize.height + lastExtraSize.height + translation.y

            extraSize.width = elastic(width, targets.map(\.width)) - initialSize.width
            extraSize.height = elastic(height, targets.map(\.height)) - initialSize.height
            onChange(contentSize)

        } else {
            // Project ~0.1s ahead. Comparing `target - v` with the current size is the
            // same as comparing `target` with `current + v` (the projected size).
            let vDX = velocity.x / 10
            let vDY = velocity.y / 10

            let target = targets.min {
                distance(to: CGSize(width: $0.width - vDX, height: $0.height - vDY)) <
                    distance(to: CGSize(width: $1.width - vDX, height: $1.height - vDY))
            } ?? initialSize

            let endResult = CGSize(width: target.width - initialSize.width, height: target.height - initialSize.height)
            withAnimation(.iSpring()) {
                extraSize = endResult
            }

            // State updates synchronously, so this is already the snapped target size
            // even though the spring is still animating on screen.
            onEnd(contentSize)
            lastExtraSize = nil
            isDragging = false
        }
    }

    /// Rubber-band: overshoot past the limits approaches `elasticitySize` but never exceeds it.
    private func elastic(_ value: CGFloat, _ limits: [CGFloat]) -> CGFloat {
        let elasticitySize: CGFloat = 20
        let clamped = min(max(value, limits.min() ?? value), limits.max() ?? value)
        let extra = value - clamped
        return clamped + elasticitySize * extra / (abs(extra) + elasticitySize)
    }

    private func distance(to size: CGSize) -> CGFloat {
        hypot(size.width - contentSize.width, size.height - contentSize.height)
    }

    var contentSize: CGSize {
        CGSize(
            width: max(config.initialSize.width + extraSize.width, 0),
            height: max(config.initialSize.height + extraSize.height, 0)
        )
    }
}

/// Kept non-generic so the keyframeAnimator's nonisolated closure doesn't capture
/// the parent view's generic `Content` metatype (non-Sendable under strict concurrency).
private struct WiggleEffect: ViewModifier {
    var isEditing: Bool
    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: CGFloat.zero, repeating: isEditing) { content, value in
                content
                    .rotationEffect(.degrees(value))
            } keyframes: { _ in
                CubicKeyframe(0.6, duration: 0.1)
                CubicKeyframe(-0.6, duration: 0.1)
            }
    }
}

/// Widget style drag handle: a rounded bottom-right corner bracket. It returns a
/// *stroked* path so `glassEffect(in:)` fills the bracket outline, not a closed area.
private struct DragShape: Shape {
    var cornerRadius: CGFloat
    var lineWidth: CGFloat
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            let radius = min(cornerRadius, rect.width, rect.height)
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))

            path
                .addArc(
                    center: CGPoint(x: rect.maxX - radius, y: rect.maxY - radius),
                    radius: radius,
                    startAngle: .degrees(0),
                    endAngle: .degrees(90),
                    clockwise: false
                )
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }.strokedPath(
            StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                lineJoin: .round
            )
        )
    }
}

private struct ResizeGesture: UIGestureRecognizerRepresentable {
    var handle: (UIPanGestureRecognizer) -> Void
    func makeUIGestureRecognizer(context _: Context) -> UIPanGestureRecognizer {
        let gesture = UIPanGestureRecognizer()
        // A second finger would shift the pan's centroid and make the size jump.
        gesture.maximumNumberOfTouches = 1
        return gesture
    }

    func updateUIGestureRecognizer(_: UIPanGestureRecognizer, context _: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context _: Context) {
        handle(recognizer)
    }
}

@available(iOS 26.0, *)
#Preview {
    WidgetStyleResizableDemo()
}
