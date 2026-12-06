//
//  TopTabsScrollAnimation.swift
//  animation
//
//  Created on 12/6/26.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A paging horizontal ScrollView with a top tab strip whose labels slide,
//  scale, blur and recolor continuously with the swipe. The selected label sits
//  centered; its neighbors peek in at the edges, smaller and blurred.
//
//  1. ONE SOURCE OF TRUTH — the main scroll offset. Nothing stores a "selected
//     index". Two `.onScrollGeometryChange` readers turn the page offset into:
//     • `scrollProgress`    = offset / width        → 0, 1, 2 … (page index)
//     • `tabScrollProgress` = visibleRect.midX / width → 0.5, 1.5 … (page center)
//     Every label effect is a pure function of these, so swipe, tap and
//     interrupted animations all stay in sync for free.
//
//  2. A MIRRORED, NON-INTERACTIVE INDICATOR SCROLLVIEW. Each label slot is one
//     container width wide (`.containerRelativeFrame(.horizontal)`), so the
//     strip is as wide as the pages. Copying the main offset into
//     `tabScrollPosition.scrollTo(x:)` keeps the current label centered;
//     `.scrollDisabled(true)` makes the strip driven-only.
//
//  3. PULLING NEIGHBORS IN — `offsetProgress`. With slots a full width apart,
//     neighbors would be off-screen. `offsetProgress = (index + 1) - indicatorProgress`
//     is 0.5 for the current tab, 1.5 for the next, -0.5 for the previous, so
//     `.offset(x: (0.5 - offsetProgress) * width / 2)` moves each neighbor half
//     a width toward the center. `indicatorProgress` is clamped to
//     [0.5, count - 0.5] so rubber-band overscroll doesn't drag the strip.
//
//  4. A TRIANGLE "SELECTEDNESS" CURVE — `cappedProgress`. `1 - |scrollProgress - index|`
//     clamped to 0…1: 1 on its own page, linearly 0 one page away. It drives
//     scale (`1 - shrinkScale … 1`), blur (`blurRadius … 0`) and color via
//     `Color.mix(with:by:)`.
//
//  5. SCALE TOWARD THE SELECTED TAB — a dynamic anchor. Anchor x is 0.5 for the
//     current tab, 0 (leading) for the right neighbor, 1 (trailing) for the left
//     one, so shrinking labels collapse toward the center instead of drifting
//     apart. y = 0.8 keeps shrunk labels roughly bottom-aligned.
//
//  6. TWO FRAMES, TWO JOBS. The inner `.containerRelativeFrame` (≈ half width)
//     plus `.contentShape(.rect)` is the TAP AREA, narrow enough that pulled-in
//     neighbors don't overlap. The outer full-width frame is the LAYOUT SLOT.
//     Order matters: the gesture attaches to the narrow frame. Tapping just
//     animates `mainScrollPosition`; points 1–5 do the rest.
//
//  Key APIs
//  ────────
//  • `ForEach(subviews:)` / `Group(subviews:)` (iOS 18+) — decompose builder
//    content into subviews to pair pages with labels and get `count`.
//  • `ScrollPosition` + `.scrollPosition(_:)` / `scrollTo(x:)` — programmatic
//    offset for both scroll views.
//  • `.onScrollGeometryChange(for:of:action:)` — derive progress from offset.
//  • `.scrollTargetBehavior(.paging)` — full-page snapping.
//  • `.safeAreaBar(edge: .top)` (iOS 26+) — pinned bar content scrolls under.
//  • `Color.mix(with:by:)` (iOS 18+) — interpolate label color.
//  • `@ContentBuilder` — iOS 27 SDK alias of `@ViewBuilder`.
//
//  Caveat: `collection.firstIndex(where:)` per label is O(n²); fine for a
//  handful of tabs.

import SwiftUI

private struct DemoItem: Identifiable {
    var id: String = UUID().uuidString
    var symbol: String
    var title: String
}

private let demoItems: [DemoItem] = [
    .init(symbol: "flame.fill", title: "Trending"),
    .init(symbol: "bolt.fill", title: "Action"),
    .init(symbol: "car.fill", title: "Racing"),
    .init(symbol: "puzzlepiece.fill", title: "Puzzle"),
    .init(symbol: "map.fill", title: "Adventure"),
]

@available(iOS 26.0, *)
struct AnimatedTopTabIndicatorsDemoView: View {
    var body: some View {
        VStack {
            AnimatedTopTabIndicators {
                ForEach(demoItems) { item in
                    Text(item.title)
                        .font(.headline)
                }
            } labels: {
                ForEach(demoItems) { item in
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.title3)

                        Text(item.title)
                            .font(.system(size: 12, weight: .medium))
                    }
                }
            }
        }
        .padding()
    }
}

@available(iOS 26.0, *)
struct AnimatedTopTabIndicators<Content: View, Label: View>: View {
    var config: Config = .init()
    @ContentBuilder var contents: Content
    @ContentBuilder var labels: Label
    /// View Properties
    @State private var containerSize: CGSize = .zero
    @State private var tabScrollProgress: CGFloat = 0
    @State private var scrollProgress: CGFloat = 0
    @State private var mainScrollPosition: ScrollPosition = .init()
    @State private var tabScrollPosition: ScrollPosition = .init()

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(subviews: contents) { subview in
                    subview
                        .containerRelativeFrame(.horizontal)
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollContentBackground(.hidden)
        .scrollPosition($mainScrollPosition)
        .onScrollGeometryChange(for: CGFloat.self, of: {
            $0.contentOffset.x + $0.contentInsets.leading
        }, action: { _, newValue in
            tabScrollPosition.scrollTo(x: newValue)
            guard containerSize != .zero else { return }
            scrollProgress = newValue / containerSize.width
        })
        .onScrollGeometryChange(for: CGFloat.self, of: {
            $0.visibleRect.midX / $0.containerSize.width
        }, action: { _, newValue in
            tabScrollProgress = newValue
        })
        .onGeometryChange(for: CGSize.self, of: {
            $0.size
        }, action: { newValue in
            containerSize = newValue
        })
        .safeAreaBar(edge: .top, spacing: 0) {
            indicatorView()
        }
    }

    @ContentBuilder
    private func indicatorView() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    Group(subviews: labels) { collection in
                        let indicatorProgress = min(max(tabScrollProgress, 0.5), CGFloat(collection.count) - 0.5)
                        ForEach(collection) { subview in
                            let index = CGFloat(collection.firstIndex(where: { $0.id == subview.id }) ?? 0)
                            let progress = scrollProgress - index
                            let cappedProgress = max(min(progress < 0 ? 1 + progress : 1 - progress, 1), 0)
                            let offsetProgress = (index + 1) - indicatorProgress

                            let scale = cappedProgress * config.shrinkScale
                            let blur = (1 - cappedProgress) * config.blurRadius
                            subview
                                .foregroundStyle(
                                    config.indicatorSecondary
                                        .mix(with: config.indicatorPrimary, by: cappedProgress)
                                )
                                .containerRelativeFrame(.horizontal) { length, _ in
                                    (length / 2) * (1 - (config.shrinkScale / 2))
                                }
                                .contentShape(.rect)
                                .onTapGesture {
                                    withAnimation(.iSpring()) {
                                        let offset = index * containerSize.width
                                        mainScrollPosition.scrollTo(x: offset)
                                    }
                                }
                                .containerRelativeFrame(.horizontal)
                                .frame(height: config.indicatorHeight)
                                .compositingGroup()
                                .blur(radius: blur)
                                .scaleEffect(
                                    (1 - config.shrinkScale) + scale,
                                    // custom positioning
                                    anchor: .init(
                                        x: config.adjustScaleAnchor ? min(max(1 - offsetProgress, 0), 1) : 0.5,
                                        y: 0.8
                                    )
                                )
                                .offset(x: (0.5 - offsetProgress) * containerSize.width / 2)
                        }
                    }
                }
            }
        }
        .scrollDisabled(true)
        .scrollIndicators(.hidden)
        .scrollPosition($tabScrollPosition)
        .frame(height: config.indicatorHeight)
    }

    struct Config {
        var indicatorPrimary: Color = .primary
        var indicatorSecondary: Color = .gray
        var indicatorHeight: CGFloat = 60
        var shrinkScale: CGFloat = 0.25
        var blurRadius: CGFloat = 1.0
        var adjustScaleAnchor: Bool = true
    }
}

@available(iOS 26.0, *)
#Preview {
    AnimatedTopTabIndicatorsDemoView()
}
