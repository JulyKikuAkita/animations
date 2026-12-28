//
//  VideoBottomSheetIOS27.swift
//  animation
//
//  Created on 12/27/26.
//  Instagram style bottom sheet interaction
//
// Learning points for this demo
// ─────────────────────────────────────────────────────────────────────────
// Tap the message icon → a comment sheet slides up to 60% height and the
// video shrinks into the space above it. Drag up to expand to full height
// (the background dims), drag down or tap the dim area to dismiss.
//
// 1. One `progress` value drives everything (0...1)
//    0.0 ... 0.6  slide-in phase: sheet offset, video scale, corner radius
//    0.6 ... 1.0  expand phase:  sheet height, background dim
//    Each phase remaps its own slice back to 0...1:
//      slide  = min(progress / 0.6, 1)
//      expand = max(progress - 0.6, 0) / 0.4
//    0.6 is the "half sheet" detent; it appears as a literal in several
//    places and they must all agree.
//
// 2. `fullScreenCover` as a transparent overlay host
//    The cover gives the sheet its own presentation layer (above the
//    player, receives its own gestures), but the system cover transition
//    and background are turned off:
//    - present/dismiss run with `disablesAnimations` so the cover just
//      appears/disappears; all visible motion comes from `progress`.
//    - `presentationBackground` replaces the opaque background with a dim
//      layer, so the player stays visible behind the sheet.
//
// 3. Present = "mount first, animate next frame"
//    `isPresented = true` and the progress animation can't happen in the
//    same update: the sheet view doesn't exist yet, so there is no 0 state
//    to animate from. The short `Task.sleep` lets the cover mount at
//    progress 0, then springs to 0.6.
//
// 4. Dismiss = "animate first, unmount on completion"
//    Animate progress → 0, then flip `isPresented` off in the completion.
//    The completion re-checks `progress == 0` because the user may have
//    grabbed the sheet again while it was closing.
//
// 5. UIKit pan instead of SwiftUI `DragGesture`
//    `UIGestureRecognizerRepresentable` exposes the delegate, which is the
//    only way to negotiate with the comments `ScrollView`'s own pan:
//    - shouldBegin: vertical drags only; at full height only downward drags
//      (upward ones belong to the scroll view).
//    - shouldBeRequiredToFailBy: the scroll view waits for the sheet pan to
//      fail while it is scrolled to the top, so pulling down at the top
//      moves the sheet instead of rubber-banding the list.
//
// 6. Release logic: project, then snap
//    projected = progress + velocity contribution
//    > 0.5 → full (1.0), < 0.4 → dismiss, otherwise back to 0.6.
//    Without the velocity term a quick flick would barely move progress
//    and snap back.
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
            // Capped at 0.6 so the video stops shrinking once the sheet passes
            // the half detent; at 0.6 the video keeps 40% height, exactly the
            // space left above the 60% sheet.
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
        // No animation: suppresses the default slide-up cover transition.
        withTransaction(transaction) {
            isPresented = true

            // Wait for the cover to mount at progress 0; animating in the same
            // update has no starting frame and the sheet would just pop in.
            // The Task body runs outside the transaction, so this spring is kept.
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
            // The user may re-grab the sheet mid-dismiss; only unmount if it
            // actually ended closed.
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
                    // Expand phase only: 0 until the half detent, then 0...1 over 0.6...1.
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
                        // `visualEffect`'s closure is nonisolated, so it can't read the
                        // main-actor `config`; capture the value instead.
                        .visualEffect { [sheetProgress = config.sheetProgress] content, _ in
                            // + bottom safe area so the sheet starts fully below the
                            // home indicator, not peeking above it.
                            let startHeight = startHeight + safeArea.bottom
                            return content
                                .offset(y: startHeight * (1 - min(sheetProgress / 0.6, 1)))
                        }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                // Replaces the cover's opaque background so the player stays visible;
                // dims only in the expand phase.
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
            // Translation is cumulative from .began, so add it to the start
            // value rather than to the current progress each frame.
            initialDragProgress = progress
        case .changed:
            guard let initialDragProgress else { return }
            // Shadows the binding; the write below must go through `self.progress`.
            let progress = -translation.y / containerSize.height
            self.progress = max(min(initialDragProgress + progress, 1), 0)
        default:
            // Covers .ended, .cancelled and .failed, so an interrupted drag still snaps.
            // `/ 15` is a tuned damping factor, not a physical projection.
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
        // Snapshot from makeCoordinator and never refreshed. Reading
        // `parent.progress` is still live only because it goes through the Binding.
        var parent: SheetGesture
        init(parent: SheetGesture) {
            self.parent = parent
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let panGesture = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = panGesture.velocity(in: panGesture.view)
            guard abs(velocity.y) > abs(velocity.x) else { return false }

            // At full height, upward drags belong to the ScrollView.
            // velocity.y > 0 means the finger is moving down.
            return parent.progress < 1 || velocity.y > 0
        }

        /// true = `otherGestureRecognizer` (the ScrollView's pan) waits for this sheet
        /// pan to fail. Asked from the sheet's side, so no access to the scroll view's
        /// delegate is needed.
        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            if let scrollView = otherGestureRecognizer.view as? UIScrollView {
                // At rest at the top, contentOffset.y is -adjustedContentInset.top, not 0.
                // floor absorbs fractional offsets left by bouncing.
                let contentOffset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
                return floor(contentOffset) <= 0
            }
            return false
        }
    }
}
