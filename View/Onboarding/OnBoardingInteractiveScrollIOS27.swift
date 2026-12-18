//
//  OnBoardingInteractiveScrollIOS27.swift
//  animation
//
//  Created on 12/18/26.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A multi-page onboarding sheet (in the style of the Health app intro) with
//  two interchangeable presentations driven by the same item list:
//  • `.inline`     — pages in a horizontal paging ScrollView; one shared
//                    Continue button and back button float above it.
//  • `.navigation` — each page is pushed onto a NavigationStack.
//
//  1. A SHEET WRAPPED AS A GENERIC VIEW MODIFIER. `onboardingSheetIOS27` takes any
//     `IntroItem` list plus a `@ContentBuilder` closure for the per-page preview,
//     so the caller owns the artwork and the component owns layout and paging.
//     `.interactiveDismissDisabled()` makes `onFinish` the only way out.
//
//  2. ONE PAGE BUILDER, TWO CONTAINERS. `itemView(_:)` (with `itemDetails(_:)`) is used both as a
//     ScrollView page and as a navigation destination; `isNavigation` toggles
//     the few differences (where the gray band lives, the title parallax, and
//     whether Continue sits inside the page).
//
//  3. PAGING WITH A BOUND POSITION. `.containerRelativeFrame(.horizontal)` makes each
//     page exactly one screen wide, `.scrollTargetLayout()` + `.scrollTargetBehavior(.paging)`
//     snap to pages, and `.scrollPosition(id:)` exposes the current page as
//     `currentScrollID`. Writing that ID inside `withAnimation` scrolls
//     programmatically, which is how Continue/Back drive the inline style.
//     `currentScrollID` starts `nil` until the user scrolls, so every lookup
//     falls back to "first page" (`?? items.first`, no back button).
//
//  4. STATIC VS. MOVING BACKGROUND. In `.inline` the gray band is drawn once as the
//     ScrollView's `.background`, sized from `previewSize` (measured with
//     `onGeometryChange`), so it stays still while the artwork slides over it.
//     In `.navigation` the band is inside each page, so it pushes with the page.
//
//  5. TITLE PARALLAX — `.visualEffect` + `bounds(of: .scrollView)`. The scroll
//     view's bounds in the title's own space shift by the page's scroll distance
//     `d`; offsetting the title by `-d` makes it move at 2× the scroll speed, so
//     titles slide out faster than their page. The `+ 30` cancels the
//     horizontal padding so a settled page has zero offset.
//
//  6. HIDDEN NAV BAR, MANUAL CHROME. `.toolbarVisibility(.hidden, for: .navigationBar)`
//     removes the system back button, so a glass back button is overlaid per
//     page (navigation) or once over the ScrollView (inline).
//
//  7. RESET ON STYLE CHANGE. `.onChange(of: style)` clears both `path` and
//     `currentScrollID` so switching styles always starts from page one.
//
//  Known gotchas
//  ─────────────
//  • `OnBoardingIntroItem.id` defaults to a fresh UUID. It's stable only because
//    `items` is a `static let`; building items inside `body` would give new IDs
//    every render and break `scrollPosition(id:)` and the navigation path.
//  • Every page writes `previewSize`. They all produce the same size, so it's
//    harmless, but only the inline style reads it.
//  • `previewBlurIntensity` is declared but never used.
//
//  Key APIs
//  ────────
//  • `.containerRelativeFrame(_:alignment:_:)` — size relative to the nearest container.
//  • `.scrollTargetLayout()`, `.scrollTargetBehavior(.paging)`, `.scrollPosition(id:)` (iOS 17+).
//  • `.visualEffect { content, proxy in }` + `proxy.bounds(of: .scrollView)` (iOS 17+).
//  • `.onGeometryChange(for:of:action:)` (iOS 18+, back-deployed to 16).
//  • `NavigationStack(path:)` + `.navigationDestination(for:)` with a `NavigationPath`.
//  • `.toolbarVisibility(_:for:)`, `.presentationCompactAdaptation(_:)`.
//  • `.buttonStyle(.glass)` / `.glassProminent`, `.buttonSizing(.flexible)` (iOS 26+).
//  • `@ContentBuilder` — iOS 27 SDK alias of `@ViewBuilder`.

import SwiftUI

@available(iOS 26.0, *)
struct Health27IntroDemo: View {
    @State private var showSheet: Bool = false
    var body: some View {
        VStack {
            Button("Show Sheet") {
                showSheet.toggle()
            }
        }
        .padding()
        .onAppear { showSheet = true }
        .onboardingSheetIOS27(
            style: .inline,
            isPresented: $showSheet,
            items: OnBoardingIntroItem.items
        ) { item in
            // provide custom view
            Group {
                if let assetImage = item.assetImage {
                    Image(assetImage)
                        .resizable()
                        .scaledToFit()
                        .offset(y: 1)
                } else {
                    UnevenRoundedRectangle(topLeadingRadius: 35, topTrailingRadius: 35)
                        .fill(Color(red: 241 / 255, green: 240 / 255, blue: 248 / 255))
                        .overlay {
                            Image(systemName: "lock.heart.fill")
                                .font(.system(size: 100))
                                .foregroundStyle(.white, .red.gradient)
                                .offset(y: 10)
                        }
                        .frame(maxWidth: 225, maxHeight: 350)
                }
            }
            .padding(.top, 40)
        } onFinish: {
            showSheet = false
        }
    }
}

protocol IntroItem: Identifiable, Hashable {
    var title: String { get }
    var description: String { get }
    var footnote: String? { get }
}

struct OnBoardingIntroItem: IntroItem {
    var id: String = UUID().uuidString
    var title: String
    var description: String
    var footnote: String?
    var assetImage: String?

    static let items: [Self] = [
        .init(title: "Welcome to Health",
              description: "Health can analyze your data, provide insights, and create suggestions "
                  + "that help you focus on the things that matter most.",
              footnote: "The Health app uses Apple Intelligence to deliver personalized experiences "
                  + "without Apple collecting your personal data.",
              assetImage: "fox"),
        .init(title: "Longevity",
              description: "Longevity gives you an overview of your long-term health, and calculates "
                  + "your Health Age to give you a sense of how well you are aging.",
              assetImage: "fox"),
        .init(title: "Browse",
              description: "Your pinned data, quick logging, and all your records are now together in one place",
              assetImage: "fox"),
        .init(title: "Private and Secure",
              description: "To protect your privacy, health data is encrypted on your device when it's locked."),
    ]
}

enum IntroStyle: String {
    case inline = "Inline"
    case navigation = "Navigation"
}

/// Helper view modifier
@available(iOS 26.0, *)
extension View {
    func onboardingSheetIOS27<Item: IntroItem>(
        style: IntroStyle,
        isPresented: Binding<Bool>,
        items: [Item],
        @ContentBuilder preview: @escaping (Item) -> some View,
        onFinish: @escaping () -> Void
    ) -> some View {
        sheet(isPresented: isPresented) {
            IOS27OnBoarding(style: style, items: items, preview: preview, onFinish: onFinish)
                .interactiveDismissDisabled()
                .presentationCompactAdaptation(.sheet)
        }
    }
}

@available(iOS 26.0, *)
private struct IOS27OnBoarding<Item: IntroItem, Preview: View>: View {
    var style: IntroStyle
    var items: [Item]
    @ContentBuilder var preview: (Item) -> Preview
    var onFinish: () -> Void
    /// View Properties
    @State private var path: NavigationPath = .init()
    @State private var currentScrollID: Item.ID?
    @State private var previewSize: CGSize = .zero
    var body: some View {
        NavigationStack(path: $path) {
            if let firstItem = items.first, style == .navigation {
                itemView(firstItem)
                    .navigationDestination(for: Item.self) { item in
                        itemView(item)
                    }
            }

            if style == .inline {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(items) { item in
                            itemView(item)
                                .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $currentScrollID)
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if let item = items.first(where: { $0.id == currentScrollID }) ?? items.first {
                        continueButton(item: item)
                            .padding(.horizontal, 30)
                            .padding(.bottom, 10)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let index = items.firstIndex(where: { $0.id == currentScrollID }), index > 0 {
                        backButton()
                    }
                }
                .background(alignment: .top) {
                    Rectangle()
                        .fill(previewBackground)
                        .frame(height: previewSize.height)
                }
            }
        }
        // reset onboarding status when style updates
        .onChange(of: style) { _, _ in
            path = .init()
            currentScrollID = nil
        }
    }

    private func itemView(_ item: Item) -> some View {
        let isNavigation = style == .navigation

        return VStack(spacing: 0) {
            ZStack {
                if isNavigation {
                    Rectangle()
                        .fill(previewBackground)
                }

                preview(item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .containerRelativeFrame(.vertical, alignment: .top) { length, _ in
                length * (isNavigation ? 0.47 : 0.5)
            }
            .clipped()
            .compositingGroup()
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: { newValue in
                previewSize = newValue
            }

            itemDetails(item)
        }
        // add manual back button b.c we hide it from toolbarVisibility
        .overlay(alignment: .topLeading) {
            if let index = items.firstIndex(where: { $0.id == item.id }), index > 0, isNavigation {
                backButton()
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func itemDetails(_ item: Item) -> some View {
        let isNavigation = style == .navigation

        return VStack(alignment: .leading, spacing: 6) {
            Text(item.title)
                .font(.title3)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .visualEffect { content, proxy in
                    let minX = (proxy.bounds(of: .scrollView)?.minX ?? 0) + 30
                    let offset = -minX
                    return content
                        .offset(x: isNavigation ? 0 : offset)
                }

            Text(item.description)
                .font(.title3)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.secondary)
                .lineLimit(6)

            Spacer(minLength: 0)

            if let footnote = item.footnote {
                Text(footnote)
                    .font(.caption2)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.leading)
                    .lineLimit(4)
                    .padding(.bottom, 18)
            }

            if isNavigation {
                continueButton(item: item)
            }
        }
        .padding([.horizontal, .top], 30)
        .padding(.bottom, 10)
    }

    private func backButton() -> some View {
        Button {
            if style == .navigation {
                path.removeLast()
            } else {
                guard let index = items.firstIndex(where: { $0.id == currentScrollID }), index > 0 else { return }
                withAnimation(contentAnimation) {
                    currentScrollID = items[index - 1].id
                }
            }
        } label: {
            Image(systemName: "chevron.left")
                .font(.headline)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.glass)
        .padding()
    }

    private func continueButton(item: Item) -> some View {
        Button {
            guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
            if index + 1 < items.count {
                if style == .navigation {
                    path.append(items[index + 1])
                } else {
                    withAnimation(contentAnimation) {
                        currentScrollID = items[index + 1].id
                    }
                }
            } else {
                onFinish()
            }
        } label: {
            Text("Continue")
                .font(.headline)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .buttonSizing(.flexible)
        .buttonBorderShape(.capsule)
    }

    private var contentAnimation: Animation = .snappy(duration: 0.45, extraBounce: 0)
    private let previewBlurIntensity: CGFloat = 15

    private var previewBackground: Color {
        let value: CGFloat = 145
        return Color(red: value / 255, green: value / 255, blue: value / 255)
    }
}

@available(iOS 26.0, *)
#Preview {
    Health27IntroDemo()
}
