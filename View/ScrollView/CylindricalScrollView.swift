//
//  CylindricalScrollView.swift
//  animation
//
//  Created on 12/5/26.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  An infinitely scrolling horizontal ScrollView whose items are laid out on a
//  rotating cylinder (a 3D carousel). The ScrollView only supplies a scroll
//  offset and momentum; every item's on-screen position is computed from it.
//
//  1. CIRCUMFERENCE = ONE ROW OF ITEMS. `radius = count * (itemWidth + spacing) / 2π`,
//     so each item's slot is exactly one arc segment. Scrolling 1pt rotates the
//     cylinder by 1pt of arc: `angle = (index * totalWidth - offset) / radius`.
//     The item whose slot is at the current offset has angle 0 (front).
//
//  2. CANCEL THE SCROLL, KEEP THE GESTURE — `.visualEffect`. Reading each item's
//     `midX` in `.scrollView(axis: .horizontal)` space and offsetting by
//     `-midX + containerWidth / 2` pins every item to the container center
//     regardless of scrolling. `radius * sin(angle)` then becomes the only
//     horizontal position. `containerSize` is captured explicitly because the
//     `visualEffect` closure is `@Sendable` and can't read `@State` directly.
//
//  3. CYLINDER LOOK, ALL FROM `angle`.
//     • `rotation3DEffect` around y by `angle` — cards face outward.
//     • `cos(angle)` is 1 at the front and -1 at the back. It's used as `.zIndex`
//       (front draws on top), mapped to 0…1 for `scaleEffect` (back shrinks by
//       `depth`), and its sign picks `backOpacity`.
//
//  4. INFINITE SCROLL BY WRAPPING ONE REVOLUTION. Trailing padding of
//     `containerWidth + spacing` makes the scrollable range
//     (`contentSize - containerSize`) exactly `count * totalWidth`, one full
//     turn. Offsets 0 and one turn give angles 2π apart, which look identical, so
//     jumping between them is invisible. The geometry reader returns the wrapped
//     offset (overshoot carried across) or `nil` when no wrap is needed, so the
//     action only fires on a wrap.
//
//  5. KEEP MOMENTUM THROUGH THE JUMP. The jump uses `scrollTo(x:)` inside a
//     `Transaction` with `scrollPositionUpdatePreservesVelocity = true`;
//     without it a programmatic scroll stops a fling dead.
//
//  6. ELEVATION AS A MOVED PIVOT — see the comments in `itemView`: offset, apply
//     the 3D rotation/scale, then undo the offset, so the effect pivots at a
//     point above/below the card and the ring looks viewed at an angle.
//
//  Key APIs
//  ────────
//  • `Group(subviews:)` (iOS 18+) — get the item count to compute the radius.
//  • `.visualEffect { content, proxy in }` — per-item, geometry-based effects
//    without layout passes or `@State`.
//  • `.onScrollGeometryChange(for:of:action:)` — offset reading and wrap detection.
//  • `ScrollPosition.scrollTo(x:)` + `Transaction.scrollPositionUpdatePreservesVelocity`.
//  • `.scrollClipDisabled()` — let cards render outside the scroll bounds.
//  • `@ContentBuilder` — iOS 27 SDK alias of `@ViewBuilder`.

import SwiftUI

struct CylindricalScrollViewDemo: View {
    var body: some View {
        NavigationStack {
            VStack {
                let colors: [Color] = [.red, .green, .blue, .orange, .yellow, .purple, .pink, .gray, .cyan, .indigo]

                CylindricalScrollView(itemWidth: 100) {
                    ForEach(colors.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 20)
                            .fill(colors[index].gradient)
                            .overlay {
                                Text("\(index)")
                                    .font(.largeTitle.bold())
                            }
                            .frame(height: 160)
                    }
                }
            }
            .navigationTitle("Cylinder ScrollView")
        }
    }
}

struct CylindricalScrollView<Content: View>: View {
    var spacing: CGFloat = 10
    var itemWidth: CGFloat
    var customization: Customization = .init()
    @ContentBuilder var contents: Content
    /// View Properties
    @State private var offset: CGFloat = 0
    @State private var containerSize: CGSize = .zero
    @State private var scrollPosition: ScrollPosition = .init()

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: spacing) {
                Group(subviews: contents) { collection in
                    let totalWidth: CGFloat = itemWidth + spacing
                    let radius: CGFloat = totalWidth * CGFloat(collection.count) / (2 * .pi)

                    ForEach(collection.indices, id: \.self) { index in
                        let subview = collection[index]
                        let angle: CGFloat = (CGFloat(index) * totalWidth - offset) / radius

                        itemView(angle: angle, radius: radius, subview: subview)
                            .frame(width: itemWidth)
                            .contentShape(.rect)
                    }
                }
            }
            .padding(.trailing, containerSize.width + spacing)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollPosition($scrollPosition)
        .onGeometryChange(for: CGSize.self) {
            $0.size
        } action: { _, newValue in
            containerSize = newValue
        }
        // using transaction and scroll position to make it infinite
        .onScrollGeometryChange(for: CGFloat?.self) {
            let totalContentWidth = $0.contentSize.width - $0.containerSize.width
            let offset = $0.contentOffset.x + $0.contentInsets.leading
            // carry the overshoot across the wrap so fast flings don't hitch
            if offset < 0 {
                return offset + totalContentWidth
            }
            if offset > totalContentWidth {
                return offset - totalContentWidth
            }
            return nil
        } action: { _, newValue in
            guard let newValue else { return }
            var transaction = Transaction()
            transaction.scrollPositionUpdatePreservesVelocity = true
            withTransaction(transaction) {
                scrollPosition.scrollTo(x: newValue)
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.contentOffset.x + $0.contentInsets.leading
        } action: { _, newValue in
            offset = newValue
        }
    }

    @ContentBuilder
    private func itemView(angle: CGFloat, radius: CGFloat, subview: Subview) -> some View {
        // set 1: front, -1: back
        let zIndex = cos(angle)
        let depth = max(min(customization.depth, 1), 0)
        let depthProgress = (zIndex + 1) / 2

        subview
            // `offset` moves the rendered content but not the layout bounds, and the
            // rotation/scale below pivot around the bounds' center. Shifting first puts
            // the pivot `elevation` away from the card, so cards shrink and tilt toward
            // that pivot and the ring looks viewed from above/below instead of edge-on.
            .offset(y: -customization.elevation)
            .rotation3DEffect(.radians(angle), axis: (x: 0, y: 1, z: 0), perspective: customization.perspective)
            .scaleEffect((1 - depth) + (depth * depthProgress))
            .opacity(zIndex >= 0 ? 1 : customization.backOpacity)
            .offset(x: radius * sin(angle))
            .visualEffect { [containerSize] content, proxy in
                let midX = proxy.frame(in: .scrollView(axis: .horizontal)).midX
                return content.offset(x: -midX + (containerSize.width / 2))
            }
            .zIndex(zIndex)
            // undo the shift so the front card still sits in its own layout slot; only
            // the pivot moved
            .offset(y: customization.elevation)
    }

    struct Customization {
        var elevation: CGFloat = -150
        var depth: CGFloat = 0.4
        var perspective: CGFloat = 0.15
        var backOpacity: CGFloat = 0.6
    }
}

#Preview {
    CylindricalScrollViewDemo()
}
