//
//  TabIconAnimation.swift
//  animation
//
//  Created on 12/14/26.
//  Thread app: featuring smooth transitions between filled SF Symbols for the active tab and regular symbols for inactive states
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A tab bar where the selected tab shows a filled, multicolor SF Symbol and the
//  other tabs show the plain outline symbol. SwiftUI's `TabView` renders tab
//  images as templates and has no separate "selected image", so this wraps a
//  plain UIKit `UITabBar` and lets UIKit swap and animate the two images.
//
//  1. TWO IMAGES PER ITEM. `UITabBarItem(title:image:selectedImage:)` takes the
//     inactive and active symbol separately; UIKit picks one based on
//     `selectedItem`. The swap needs no animation code on our side.
//
//  2. KEEP THE ACTIVE COLORS — `.alwaysOriginal`. A tab bar tints item images as
//     templates (one flat color). `SymbolConfiguration.preferringMulticolor()`
//     alone is not enough; the image must also be `.withRenderingMode(.alwaysOriginal)`
//     or the tab bar paints over the multicolor fill. The inactive image stays a
//     template so it gets the system's unselected gray. (See `ColorTransitionTab`
//     in Model/TabiOS17.swift; the filled name is `rawValue + ".fill"`.)
//
//  3. DECLARATIVE ITEMS — `@resultBuilder`. `TabLabelBuilder.buildBlock` is
//     variadic, so the trailing closure lists `TabLabel`s like views and the
//     builder hands the representable a plain `[TabLabel<Value>]`. Generic over
//     `Value: Hashable` so any enum can drive the selection.
//
//  4. TWO-WAY SELECTION SYNC.
//     • UIKit → SwiftUI: `item.tag = index` maps a tapped item back to its label;
//       the coordinator (as `UITabBarDelegate`) writes `selection`.
//     • SwiftUI → UIKit: `updateUIView` selects the matching item when
//       `selection` changes from outside (the "showBadge" button). The
//       `tag != labelIndex` check skips re-selecting what is already selected.
//
//  5. `makeUIView` RUNS ONCE. Anything that can change later (badge, symbols)
//     must be re-applied in `updateUIView` — here `updateLabel` refreshes
//     `badgeValue`, `image`, and `selectedImage` on the existing items.
//
//  6. COORDINATOR HOLDS A COPY OF `parent`. It is captured once in
//     `makeCoordinator`. That works here because the `@Binding` points at the same
//     storage and label values never change; if labels could be added, removed,
//     or reordered, refresh it with `context.coordinator.parent = self` in
//     `updateUIView`.
//
//  Key APIs
//  ────────
//  • `UIViewRepresentable` + `Coordinator` — host a UIKit control, bridge its delegate.
//  • `UITabBarItem(title:image:selectedImage:)`, `badgeValue`, `UITabBar.selectedItem`.
//  • `UIImage.SymbolConfiguration.preferringMulticolor()` + `.withRenderingMode(.alwaysOriginal)`.
//  • `@resultBuilder` with a variadic `buildBlock`.

import SwiftUI

struct TabIconTransitionDemo: View {
    @State private var activeTab: ColorTransitionTab = .feed
    @State private var showBadge: Bool = false
    var body: some View {
        VStack {
            Spacer(minLength: 0)
            Button("showBadge") {
                activeTab = .favorites
                showBadge.toggle()
            }
            Spacer(minLength: 0)
            TabIconColorTransitionTabBar(selection: $activeTab) {
                TabLabel(
                    value: ColorTransitionTab.feed,
                    activeSymbol: ColorTransitionTab.feed.activeImage,
                    inActiveSymbol: ColorTransitionTab.feed.inactiveImage
                )

                TabLabel(
                    value: ColorTransitionTab.messages,
                    activeSymbol: ColorTransitionTab.messages.activeImage,
                    inActiveSymbol: ColorTransitionTab.messages.inactiveImage
                )

                TabLabel(
                    value: ColorTransitionTab.favorites,
                    activeSymbol: ColorTransitionTab.favorites.activeImage,
                    inActiveSymbol: ColorTransitionTab.favorites.inactiveImage,
                    badgeString: showBadge ? "10+" : nil
                )

                TabLabel(
                    value: ColorTransitionTab.profile,
                    activeSymbol: ColorTransitionTab.profile.activeImage,
                    inActiveSymbol: ColorTransitionTab.profile.inactiveImage
                )
            }
        }
        .ignoresSafeArea(.all, edges: .bottom)
    }
}

struct TabLabel<Value: Hashable> {
    var value: Value
    var title: String?
    var activeSymbol: UIImage?
    var inActiveSymbol: UIImage?
    var badgeString: String?
}

@resultBuilder
struct TabLabelBuilder {
    static func buildBlock<Value: Hashable>(_ label: TabLabel<Value>...) -> [TabLabel<Value>] {
        label
    }
}

struct TabIconColorTransitionTabBar<Value: Hashable>: UIViewRepresentable {
    var tint: Color = .accentColor
    @Binding var selection: Value
    @TabLabelBuilder var labels: [TabLabel<Value>]

    func makeUIView(context: Context) -> UITabBar {
        var items: [UITabBarItem] = []
        let activeIndex: Int = labels.firstIndex(where: { $0.value == selection }) ?? 0
        for (index, label) in labels.enumerated() {
            let item = UITabBarItem(
                title: label.title, image: label.inActiveSymbol, selectedImage: label.activeSymbol
            )
            item.tag = index
            item.badgeValue = label.badgeString
            items.append(item)
        }
        let tabBar = UITabBar()
        tabBar.setItems(items, animated: false)
        tabBar.selectedItem = items[activeIndex]
        tabBar.tintColor = UIColor(tint)
        tabBar.delegate = context.coordinator
        return tabBar
    }

    func updateUIView(_ uiView: UITabBar, context _: Context) {
        // updating selection from outside label contents
        if let selectedItem = uiView.selectedItem,
           let labelIndex = labels.firstIndex(where: { $0.value == selection }),
           selectedItem.tag != labelIndex
        {
            uiView.selectedItem = uiView.items?[labelIndex]
        }
        updateLabel(uiView)
    }

    private func updateLabel(_ tabBar: UITabBar) {
        guard let items = tabBar.items else { return }
        for (index, item) in items.enumerated() {
            if labels.indices.contains(index) {
                item.badgeValue = labels[index].badgeString
                item.selectedImage = labels[index].activeSymbol
                item.image = labels[index].inActiveSymbol
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    class Coordinator: NSObject, UITabBarDelegate {
        var parent: TabIconColorTransitionTabBar
        init(parent: TabIconColorTransitionTabBar) {
            self.parent = parent
        }

        func tabBar(_: UITabBar, didSelect item: UITabBarItem) {
            guard parent.labels.indices.contains(item.tag) else { return }
            parent.selection = parent.labels[item.tag].value
        }
    }
}

#Preview {
    TabIconTransitionDemo()
}
