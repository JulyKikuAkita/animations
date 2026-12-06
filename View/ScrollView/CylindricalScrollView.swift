//
//  CylindricalScrollView.swift
//  animation
//
//  Created on 12/5/26.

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
