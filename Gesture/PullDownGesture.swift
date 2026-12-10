//
//  PullDownGesture.swift
//  animation
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A `.pullDownGesture` modifier for ScrollView that reports a UIKit pan's
//  state, translation and velocity, so a pull-down at the top of a list can
//  drive custom UI (e.g. expanding a search bar) without fighting the scroll.
//
//  1. UIKIT GESTURES IN SWIFTUI — `UIGestureRecognizerRepresentable` (iOS 18+).
//     `makeUIGestureRecognizer` builds the recognizer, `handleUIGestureRecognizerAction`
//     fires on every state change, and the Coordinator is the recognizer's
//     delegate. A plain SwiftUI `DragGesture` can't express the delegate rules
//     below (fail requirements, simultaneous recognition with the scroll pan).
//
//  2. ONLY START ON A DOWNWARD SWIPE. `gestureRecognizerShouldBegin` checks the
//     initial velocity: vertical dominant and `y > 0`. Upward or horizontal pans
//     never begin, so normal scrolling is untouched.
//
//  3. TWO WAYS TO COEXIST WITH THE SCROLL VIEW, picked by `allowsOverScroll`:
//     • `true` — `shouldRecognizeSimultaneouslyWith` the scroll view's own
//       `panGestureRecognizer` while at the top. Both run, so the list also
//       rubber-bands while the pull is tracked.
//     • `false` — `shouldBeRequiredToFailBy` returns true at the top, making the
//       scroll pan wait for this gesture to fail. The list stays put (no bounce)
//       while this gesture owns the pull.
//
//  4. "AT TOP" MEANS `contentOffset.y + adjustedContentInset.top <= 0`. The
//     resting offset is `-adjustedContentInset.top` (safe area, bars), not 0, so
//     comparing `contentOffset.y` alone fails under a navigation/safe-area bar.
//
//  5. `@MainActor` ON THE EXTENSION METHOD. The representable protocol is
//     main-actor isolated, so `CustomPullDownGesture`'s init is too. Methods in a
//     `View` extension are not isolated automatically (only protocol
//     requirements like `body` are), so the method must opt in.
//
//  Caveat: the Coordinator keeps the `parent` copy from `makeCoordinator`, and
//  `updateUIGestureRecognizer` is empty, so changing `allowsOverScroll` after the
//  view is created has no effect.
//
//  Key APIs
//  ────────
//  • `UIGestureRecognizerRepresentable` + `makeCoordinator(converter:)`.
//  • `UIGestureRecognizerDelegate` — `gestureRecognizerShouldBegin`,
//    `shouldBeRequiredToFailBy`, `shouldRecognizeSimultaneouslyWith`.
//  • `UIScrollView.adjustedContentInset`.

import SwiftUI

extension ScrollView {
    @MainActor
    func pullDownGesture(
        allowsOverScroll: Bool = true,
        result: @escaping (_ state: UIPanGestureRecognizer.State, _ translation: CGPoint, _ velocity: CGPoint) -> Void
    ) -> some View {
        gesture(
            CustomPullDownGesture(allowsOverScroll: allowsOverScroll) { gesture in
                let translation = gesture.translation(in: gesture.view)
                let velocity = gesture.velocity(in: gesture.view)
                let state = gesture.state
                result(state, translation, velocity)
            }
        )
    }
}

private struct CustomPullDownGesture: UIGestureRecognizerRepresentable {
    var allowsOverScroll: Bool
    var handle: (UIPanGestureRecognizer) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let gesture = UIPanGestureRecognizer()
        gesture.delegate = context.coordinator
        gesture.maximumNumberOfTouches = 1
        return gesture
    }

    func updateUIGestureRecognizer(
        _: UIPanGestureRecognizer,
        context _: Context
    ) {}

    func handleUIGestureRecognizerAction(
        _ recognizer: UIPanGestureRecognizer,
        context _: Context
    ) {
        handle(recognizer)
    }

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(parent: self)
    }

    class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: CustomPullDownGesture
        init(parent: CustomPullDownGesture) {
            self.parent = parent
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if let panGesture = gestureRecognizer as? UIPanGestureRecognizer {
                let velocity = panGesture.velocity(in: panGesture.view)
                let isVerticalSwipe = abs(velocity.y) > abs(velocity.x)
                return isVerticalSwipe && velocity.y > 0
            }
            return false
        }

        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if parent.allowsOverScroll {
                return false
            }

            if let scrollView = otherGestureRecognizer.view as? UIScrollView {
                return atTop(scrollView)
            }
            return false
        }

        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard parent.allowsOverScroll,
                  let scrollView = otherGestureRecognizer.view as? UIScrollView,
                  otherGestureRecognizer == scrollView.panGestureRecognizer
            else {
                return false
            }
            return atTop(scrollView)
        }

        private func atTop(_ scrollView: UIScrollView) -> Bool {
            scrollView.contentOffset.y + scrollView.adjustedContentInset.top <= 0
        }
    }
}
