//
//  VideoBottomSheetIOS27.swift
//  animation
//
//  Created on 12/27/26.
//  Instagram style bottom sheet interaction
//
import SwiftUI

@available(iOS 26.0, *)
struct VideoBottomSheetIOS27Demo: View {
    var body: some View {
        VideoPlayerSheet {
            PlayerView()
        } sheet: {
            DummyCommentView()
        }
    }
}

struct PlayerView: View {
    @Environment(VideoPlayerSheetConfig.self) private var config
    var body: some View {
        GeometryReader {
            let scale = 1 - min(config.sheetProgress, 0.6)
            let size = $0.size
                .applying(.init(scaleX: 1, y: scale))

            Image(.fox)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(.rect(cornerRadius: min(config.sheetProgress, 0.6) * 20))
                .frame(width: size.width, height: size.height)
                .frame(width: .infinity, height: .infinity, alignment: .top)
        }
        .background {
            Rectangle()
                .fill(.black)
                .ignoresSafeArea()
        }
        .overlay(alignment: .bottomTrailing) {
            controlsView()
        }
    }

    private func controlsView() -> some View {
        VStack(spacing: 30) {
            let icons = [
                "suit.heart",
                "message",
                "arrow.2.squarepath",
                "paperplane",
                "bookmark",
                "text.line.2.summary",
            ]

            ForEach(icons, id: \.self) { icon in
                Button {
                    if icon == "message" {
                        config.present()
                    }
                } label: {
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(Color.white)
                }
            }
        }
        .padding(20)
        .padding(.bottom, 10)
    }
}

@available(iOS 26.0, *)
struct DummyCommentView: View {
    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 15) {
                Text(dummyTitle)
                    .fontWeight(.semibold)
                    .padding(.top, 10)

                Rectangle()
                    .foregroundStyle(.clear)
                    .frame(height: 2000)
            }
            .padding(15)
        }
        .safeAreaInset(edge: .bottom, spacing: 15) {
            TextField("Message", text: .constant(""))
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.horizontal, 15)
                .padding(.bottom, 5)
        }
    }
}

@Observable
class VideoPlayerSheetConfig {
    fileprivate var isPresented: Bool = false
    fileprivate var progress: CGFloat = 0

    fileprivate var containerSize: CGSize?
    fileprivate var safeArea: EdgeInsets?
    init() {}

    func present() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPresented = true

            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.02))
                withAnimation(.interpolatingSpring(duration: 0.3, bounce: 0, initialVelocity: 0)) {
                    progress = 0.6
                }
            }
        }
    }

    func dismiss() {
        withAnimation(.interpolatingSpring(), completionCriteria: .logicallyComplete) {
            progress = 0
        } completion: { [weak self] in
            guard let self, isPresented, progress == 0 else { return }
            reset()
        }
    }

    private func reset() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPresented = false
            progress = 0
            containerSize = nil
            safeArea = nil
        }
    }

    var sheetProgress: CGFloat {
        progress
    }
}

struct VideoPlayerSheet<Player: View, Sheet: View>: View {
    @ContentBuilder var player: Player
    @ContentBuilder var sheet: Sheet
    /// View Properties
    @State private var config: VideoPlayerSheetConfig = .init()
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        player
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .fullScreenCover(isPresented: $config.isPresented) {
                GeometryReader { proxy in
                    let startHeight = proxy.size.height * 0.6
                    let remainHeight = proxy.size.height * 0.4
                    let safeArea = proxy.safeAreaInsets
                    let frameProgress = (config.progress > 0.6 ? config.progress - 0.6 : 0) / 0.4

                    sheet
                        .frame(maxWidth: .infinity)
                        .frame(height: startHeight + (remainHeight * frameProgress))
                        .overlay(alignment: .top) { // indicator
                            Capsule()
                                .fill(.gray)
                                .frame(width: 45, height: 4)
                                .padding(.top, 15)
                                .contentShape(.rect)
                        }
                        .background {
                            Rectangle()
                                .fill(.windowBackground)
                                .overlay(.gray.opacity(colorScheme == .dark ? 0.25 : 0))
                                .ignoresSafeArea(.all, edges: .bottom)
                        }
                        .mask {
                            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
                                .ignoresSafeArea(.all, edges: .bottom)
                        }
                        .contentShape(.rect)
                        .compositingGroup()
                        .gesture(
                            SheetGesture(
                                containerSize: proxy.size,
                                progress: $config.progress
                            ) {
                                config.dismiss()
                            }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .visualEffect { [sheetProgress = config.sheetProgress] content, _ in
                            let startHeight = startHeight + safeArea.bottom
                            return content
                                .offset(y: startHeight * (1 - min(sheetProgress / 0.6, 1)))
                        }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .presentationBackground {
                    let opacity = config.progress > 0.6 ? (config.progress - 0.6) / 0.4 : 0
                    Rectangle()
                        .fill(.black.opacity(0.45 * opacity))
                        .contentShape(.rect)
                        .onTapGesture {
                            config.dismiss()
                        }
                }
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: { newValue in
                    config.containerSize = newValue
                }
                .onGeometryChange(for: EdgeInsets.self) {
                    $0.safeAreaInsets
                } action: { newValue in
                    config.safeArea = newValue
                }
            }
            .environment(config)
    }
}

@available(iOS 26.0, *)
#Preview {
    VideoBottomSheetIOS27Demo()
}

private struct SheetGesture: UIGestureRecognizerRepresentable {
    var containerSize: CGSize
    @Binding var progress: CGFloat
    var onDismiss: () -> Void
    /// View Properties
    @State private var initialDragProgress: CGFloat?

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let gesture = UIPanGestureRecognizer()
        gesture.delegate = context.coordinator
        return gesture
    }

    func updateUIGestureRecognizer(_: UIPanGestureRecognizer, context _: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context _: Context) {
        let state = recognizer.state
        let translation = recognizer.translation(in: recognizer.view)
        let velocity = recognizer.velocity(in: recognizer.view)

        switch state {
        case .began:
            initialDragProgress = progress
        case .changed:
            guard let initialDragProgress else { return }
            let progress = -translation.y / containerSize.height
            self.progress = max(min(initialDragProgress + progress, 1), 0)
        default:
            let velocityProgress = -(velocity.y / 15) / containerSize.height
            let result = velocityProgress + progress
            if result > 0.5 {
                withAnimation(.iSpring()) {
                    progress = 1.0
                }
            } else if result < 0.4 {
                onDismiss()
            } else {
                withAnimation(.iSpring()) {
                    progress = 0.6
                }
            }
            initialDragProgress = nil
        }
    }

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(parent: self)
    }

    class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SheetGesture
        init(parent: SheetGesture) {
            self.parent = parent
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let panGesture = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = panGesture.velocity(in: panGesture.view)
            guard abs(velocity.y) > abs(velocity.x) else { return false }

            return parent.progress < 1 || velocity.y > 0
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            if let scrollView = otherGestureRecognizer.view as? UIScrollView {
                let contentOffset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
                return floor(contentOffset) <= 0
            }
            return false
        }
    }
}
