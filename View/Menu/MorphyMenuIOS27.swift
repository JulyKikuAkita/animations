//
//  MorphyMenuIOS27.swift
//  animation
//
//  Created on 12/3/26.
import SwiftUI

@available(iOS 26.0, *)
struct FloatingMenu27Demo: View {
    var body: some View {
        NavigationStack {
            VStack {
                MorphingMenuIOS27 {
                    Image(systemName: "plus")
                        .font(.title3)
                        .frame(width: 30, height: 40)
                } contents: {
                    MenuContent {
                        itemView(title: "Camera", image: "fox_outline")
                    } content: {
                        Text("Camera")
                    }

                    MenuContent {
                        itemView(title: "Store", image: "sloth")
                    } content: {}

                    MenuContent {
                        itemView(title: "Audio", image: "owl")
                    } content: {}

                    MenuContent {
                        itemView(title: "Check In", image: "fox_color")
                    } content: {}
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .navigationTitle("Morphing Menu")
        }
    }

    private func itemView(title: String, image: String) -> some View {
        HStack(spacing: 20) {
            Image(image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 33, height: 33)
                .clipShape(.circle)

            Text(title)
                .font(.title3)
                .fontWeight(.medium)
                .foregroundStyle(Color.primary)

            Spacer(minLength: 0)
        }
        .padding(.trailing, 30)
    }
}

/// MenuContent lives inside the popover, so it can't see MorphingMenuIOS27's @Namespace directly.
/// The environment carries it down; without it MenuContent renders nothing.
private extension EnvironmentValues {
    @Entry var namespace: Namespace.ID?
}

/// Content view type with label and expanded content
struct MenuContent<Label: View, Content: View>: View {
    @ContentBuilder var label: Label
    @ContentBuilder var content: Content
    /// View Properties
    @State private var showContent: Bool = false
    @Environment(\.namespace) private var namespace
    var body: some View {
        if let namespace {
            Button {
                showContent.toggle()
            } label: {
                label
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .fullScreenCover(isPresented: $showContent) {
                // Second morph: zooms out of the whole popover ("MENUVIEW"), not the tapped row.
                content
                    .navigationTransition(.zoom(sourceID: "MENUVIEW", in: namespace))
            }
        }
    }
}

/// Restricts `contents` to MenuContent at compile time: any other view fails to build.
/// Only plain sequential items are supported; `if`/`for` would need buildOptional/buildEither/buildArray.
@resultBuilder struct MorphingMenuBuilder {
    static func buildPartialBlock<C, D>(first: MenuContent<C, D>) -> MenuContent<C, D> {
        first
    }

    static func buildPartialBlock<A: View, C, D>(
        accumulated: A, next: MenuContent<C, D>
    ) -> TupleView<(A, MenuContent<C, D>)> {
        TupleView((accumulated, next))
    }
}

@available(iOS 26.0, *)
struct MorphingMenuIOS27<ButtonLabel: View, Content: View>: View {
    var spacing: CGFloat = 25
    @ContentBuilder var label: ButtonLabel
    @MorphingMenuBuilder var contents: Content
    /// View Properties
    @State private var showMenu: Bool = false
    @Namespace private var namespace
    var body: some View {
        Button {
            showMenu.toggle()
        } label: {
            label
                .contentShape(.rect)
                .matchedTransitionSource(id: "MENUSOURCE", in: namespace)
        }
        .buttonStyle(.glass)
        .popover(isPresented: $showMenu) {
            // First morph: the popover zooms out of the button ("MENUSOURCE"), and also
            // registers itself as the source ("MENUVIEW") for each item's full-screen cover.
            menuView()
                .matchedTransitionSource(id: "MENUVIEW", in: namespace)
                .navigationTransition(.zoom(sourceID: "MENUSOURCE", in: namespace))
                // iPhone turns popovers into sheets by default; keep it a popover.
                .presentationCompactAdaptation(.popover)
                .environment(\.namespace, namespace)
        }
    }

    @ContentBuilder
    private func menuView() -> some View {
        VStack(spacing: spacing) {
            // Modifiers on ForEach(subviews:) apply to each item, not to the stack.
            ForEach(subviews: contents) { subview in
                subview
            }
            .padding(.leading, 12)
            .padding(.vertical, 4)
        }
        // Keeps the first/last rows clear of the popover's rounded corners.
        .padding(.vertical, 12)
        // The popover can propose less than the rows' ideal width, which truncates titles.
        // Sizing to the ideal size keeps every label on one line at full width.
        .fixedSize()
    }
}

@available(iOS 26.0, *)

#Preview {
    FloatingMenu27Demo()
}
