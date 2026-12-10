//
//  TopFloatingSearchBar.swift
//  animation
//
//  Created on 12/9/26.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A Liquid Glass search capsule floating between the top bar buttons. Pulling
//  the list down (or tapping the capsule) morphs it into a tall glass panel of
//  search results while the page behind blurs out.
//
//  1. ONE `expandedProgress` DRIVES EVERYTHING. The pull gesture writes it live
//     (0…1, slightly more on overshoot). Page blur, top bar fade/blur, capsule
//     height and capsule width are all interpolated from it, so the morph
//     follows the finger exactly. `isExpanded` is the committed state and gates
//     hit testing, result visibility and keyboard focus.
//
//  2. PROGRESS MATH in the `.pullDownGesture` closure:
//     • `progress = translation.y / 200`, clamped to 0…1.
//     • `springProgress` — pulling past 200pt adds up to 0.2 more over the next
//       720pt, a rubber band that stretches the panel past full height.
//     • On release, `progress + velocityProgress > 0.5` decides expand/collapse,
//       so a short fast flick still opens it.
//
//  3. CAPSULE → PANEL GEOMETRY in `TopFloatingSearchBar`:
//     • Height lerps `searchBarHeight` (45) → `contentHeight` (290).
//     • Horizontal padding `60 * (1 - progress)` leaves room for the bar buttons
//       when collapsed and reaches full width when expanded.
//     • Same `cornerRadius: 30` for `clipShape` and `glassEffect`, so the glass
//       and the clipped content stay one shape at every size.
//     • `.geometryGroup()` makes the morph animate as one geometry, so the inner
//       ScrollView/search bar don't animate their own frames separately.
//
//  4. TAP TARGETS THAT SWITCH WITH STATE. Clear `Rectangle` + `.contentShape(.rect)`
//     overlays catch taps: on the page (collapse, hit testable only when
//     expanded) and on the capsule (expand, present only when collapsed, with
//     `.transition(.identity)` so it disappears instantly instead of fading).
//
//  5. FOCUS AFTER THE SPRING. `isFocused` follows `isExpanded` after a 0.06s
//     delay so the keyboard doesn't fight the expand animation.
//
//  Both views define the same `.bouncy(duration: 0.4, extraBounce: 0)`; keep
//  them in sync or the drag release and the tap expand/collapse will feel different.
//
//  Key APIs
//  ────────
//  • `.pullDownGesture(allowsOverScroll:)` — see PulldownGesture.swift.
//  • `.safeAreaBar(edge:spacing:)` (iOS 26) — top bar content that insets the scroll.
//  • `.glassEffect(.regular.interactive(), in:)` and `.buttonStyle(.glass)` (iOS 26).
//  • `.scrollEdgeEffectStyle(.hard/.soft, for: .top)` (iOS 26).
//  • `.compositingGroup()` before `.blur` — blur the page as one layer.

import SwiftUI

@available(iOS 26.0, *)
struct TopFloatingSearchBarDemoView: View {
    @State private var expandedProgress: CGFloat = 0
    @State private var isExpanded: Bool = false
    var body: some View {
        ScrollView(.vertical) {
            VStack {
                ForEach(1 ... 100, id: \.self) { _ in
                    Rectangle()
                        .foregroundStyle(.gray.secondary)
                        .frame(height: 50)
                }
            }
            .padding(15)
        }
        .pullDownGesture(allowsOverScroll: true) { state, translation, velocity in
            let distance: CGFloat = 200
            let progress = max(min(translation.y / distance, 1), 0)
            let springProgress = min(max(translation.y - distance, 0) / 720, 1) * 0.2
            let velocityProgress = max(min((velocity.y / 10) / distance, 1), 0)

            if state == .began || state == .changed {
                expandedProgress = progress + springProgress
            } else {
                withAnimation(animation) {
                    if (progress + velocityProgress) > 0.5 {
                        expandedProgress = 1
                        isExpanded = true
                    } else {
                        expandedProgress = 0
                        isExpanded = false
                    }
                }
            }
        }
        .compositingGroup()
        .blur(radius: expandedProgress * 12)
        .overlay {
            Rectangle()
                .foregroundStyle(.clear)
                .contentShape(.rect)
                .onTapGesture {
                    withAnimation(animation) {
                        expandedProgress = 0
                        isExpanded = false
                    }
                }
                .allowsHitTesting(isExpanded)
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            HStack {
                Button {} label: {
                    Image(systemName: "text.menu")
                        .frame(width: 20, height: 30)
                }

                Spacer(minLength: 0)

                Button {} label: {
                    Image(systemName: "bell.badge")
                        .frame(width: 20, height: 30)
                }
            }
            .buttonStyle(.glass)
            .compositingGroup()
            .opacity(1 - expandedProgress)
            .blur(radius: 5 * expandedProgress)
            .padding(.horizontal, 15)
            .frame(height: 45)
            .padding(.vertical, 10)
        }
        .overlay(alignment: .top) {
            TopFloatingSearchBar(progress: $expandedProgress, isExpanded: $isExpanded)
                .padding(.top, 10)
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
    }

    private var animation: Animation = .bouncy(duration: 0.4, extraBounce: 0)
}

@available(iOS 26.0, *)
struct TopFloatingSearchBar: View {
    @Binding var progress: CGFloat
    @Binding var isExpanded: Bool
    /// View Properties
    @State private var searchText: String = ""
    @FocusState private var isFocused: Bool
    var body: some View {
        let height: CGFloat = searchBarHeight + (contentHeight - searchBarHeight) * progress

        ScrollView(.vertical) {
            LazyVStack(spacing: 12) {
                placeHolderSearchResults()
            }
            .opacity(isExpanded ? 1 : 0)
            .padding(15)
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            searchBar()
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(height: height)
        .allowsHitTesting(isExpanded)
        .overlay {
            // tap to expand
            if !isExpanded {
                Rectangle()
                    .foregroundStyle(.clear)
                    .contentShape(.rect)
                    .onTapGesture {
                        withAnimation(animation) {
                            progress = 1
                            isExpanded = true
                        }
                    }
                    .transition(.identity)
            }
        }
        .clipShape(.rect(cornerRadius: 30))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 30))
        // Max button size on both side is 60
        .padding(.horizontal, 60 * (1 - progress))
        .padding(.horizontal, 15)
        .geometryGroup()
    }

    private func searchBar() -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search...", text: $searchText)
                .focused($isFocused)
        }
        .padding(.horizontal, 15)
        .frame(height: searchBarHeight)
        // slight top padding
        .padding(.top, 5 * progress)
        .onChange(of: isExpanded) { _, newValue in
            // Little delay for animation to wrap up
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                isFocused = newValue
            }
        }
    }

    private let contentHeight: CGFloat = 290
    private let searchBarHeight: CGFloat = 45
    private var animation: Animation = .bouncy(duration: 0.4, extraBounce: 0)

    private func placeHolderSearchResults() -> some View {
        ForEach(1 ... 10, id: \.self) { _ in
            HStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .frame(width: 45, height: 45)

                VStack(alignment: .leading, spacing: 6) {
                    Capsule()
                        .frame(height: 8)
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, 30)

                    Capsule()
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, 80)

                    HStack(spacing: 6) {
                        Capsule()
                            .frame(width: 40, height: 6)

                        Capsule()
                            .frame(width: 60, height: 6)
                    }
                }
            }

            Image(systemName: "chevron.right")
                .font(.footnote)
                .fontWeight(.semibold)
        }
        .foregroundStyle(.gray.tertiary)
    }
}

@available(iOS 26.0, *)
#Preview {
    TopFloatingSearchBarDemoView()
}
