//
//  HoldToConfirmSheet.swift
//  animation
//
//  Created on 12/5/26.
//
//  SwiftUI learning notes — key takeaways in this file:
//
//  A destructive-action confirmation sheet where the user must press and hold
//  the button for `holdDuration` seconds. While holding, a fill sweeps across
//  the button, the icon wiggles and a ring pulses. Releasing early shakes the
//  button; finishing runs an async action, then shows a success state and
//  dismisses.
//
//  1. A SHEET WRAPPED AS A VIEW MODIFIER. `confirmationDialog(config:isPresented:action:)`
//     reuses SwiftUI's name (the `config:` label makes it a new overload) and
//     presents a `.sheet` with a fixed `.height(350)` detent. A near-transparent
//     `.presentationBackground` lets the iOS 26 Liquid Glass material show.
//
//  2. A STATE MACHINE IN A FEW BOOLS.
//     idle → `isHolding` → (`holdDuration` reaches the limit) → `isScheduled`
//          → (`await action()`) → `isCompleted` → dismiss after 1.8s
//     Early release → `failTrigger.toggle()` and `holdDuration` animates back to 0.
//     The button's icon, text, colors and the close button are all derived
//     from these flags, never set imperatively.
//
//  3. RAW PRESS EVENTS FROM A LONG PRESS. `.onLongPressGesture(minimumDuration: 0)`
//     with `onPressingChanged` gives you press-down and press-up. The hold time
//     is measured separately, so the gesture itself never "completes".
//
//  4. A TIMER TIED TO A VIEW'S LIFETIME. The `Timer.publish` lives on a clear view
//     that exists only while `isHolding && !isScheduled`. Inserting it starts the
//     timer, and its `onDisappear` is the release signal. Nothing has to be
//     invalidated by hand.
//
//  5. A CHEAP PROGRESS FILL. `scaleEffect(x:anchor: .leading)` on a background
//     rectangle, then `.clipShape(.capsule)`. It's a render-only transform, so
//     no layout pass, and clipping after scaling keeps the rounded ends.
//
//  6. LAYERED FEEDBACK, EACH WITH ITS OWN DRIVER.
//     • Haptics: `.sensoryFeedback(_:trigger:condition:)` with `{ $1 }` fires
//       only on false → true. The toggled `failTrigger` uses a plain `trigger:`
//       instead, since both directions mean "failed again".
//     • Wiggle: `keyframeAnimator(repeating:)` loops while active.
//     • Fail shake: `keyframeAnimator(trigger:)` plays once per toggle.
//     • Pulse ring: a `MoveKeyframe` restarts each pulse from scale 1, and the
//       scoped `.animation(_:body:)` keeps the opacity fade separate from the
//       keyframed scale.
//
//  7. SUCCESS STATE. `.transition(.symbolEffect(.drawOn))` (iOS 26) draws the
//     checkmark in. `BurstAnimationView` chains two animation phases with
//     `withAnimation(_:completionCriteria: .logicallyComplete) { } completion: { }`.
//
//  8. CONCRETE `ViewModifier`s OVER GENERIC `extension View` METHODS for
//     `keyframeAnimator`, to avoid a Sendable warning about capturing the
//     generic `Self.Type` (see the doc comment on `WiggleModifier`).
//
//  Known gotchas (detailed inline)
//  ───────────────────────────────
//  • The demo attaches the modifier twice to the same binding, so only one sheet shows.
//  • The action runs in an unstructured `Task`, so it isn't cancelled if the sheet closes.
//  • Counting 0.01s timer ticks drifts, and the `.default` run loop mode pauses
//    during UIKit tracking.
//
//  Key APIs
//  ────────
//  • `.presentationDetents`, `.presentationBackground`, `.interactiveDismissDisabled(_:)`.
//  • `.onLongPressGesture(minimumDuration:perform:onPressingChanged:)`.
//  • `.sensoryFeedback(_:trigger:condition:)` (iOS 17+).
//  • `keyframeAnimator(initialValue:repeating:|trigger:)`, `MoveKeyframe`,
//    `LinearKeyframe`, `CubicKeyframe` (iOS 17+).
//  • `.animation(_:body:)` — scoped animation (iOS 17+).
//  • `withAnimation(_:completionCriteria:_:completion:)` (iOS 17+).
//  • `.transition(.symbolEffect(.drawOn))`, `.buttonStyle(.glass)` (iOS 26+).

import Combine
import SwiftUI

@available(iOS 26.0, *)
struct HoldConfirmSheetDemoView: View {
    @State private var showDialog: Bool = false
    var body: some View {
        NavigationStack {
            VStack {
                Button("Show Sheet") {
                    showDialog.toggle()
                }
            }
            // Gotcha: both this and the outer modifier present a sheet from the same `showDialog`
            // binding. SwiftUI only presents one sheet per binding change, so keep just one.
            .confirmationDialog(config: .init(), isPresented: $showDialog) {}
            .navigationTitle("Confirmation Dialog")
        }
        .confirmationDialog(config: .init(), isPresented: $showDialog) {
            try? await Task.sleep(for: .seconds(1.5))
        }
        .onAppear {
            showDialog = true
        }
    }
}

struct HoldConfirmationConfig {
    var tint: Color = .red
    var symbol: String = "trash"
    var title: String = "Delete Account?"
    var description: String = dummyTitle
    var buttonText: String = "Hold to Delete"
    var processingButtonText: String = "Deleting..."
    var completedButtonText: String = "Deleted"
    var buttonTextColor: Color = .white
    var buttonProgressTint: Color = .black
    var cautionText: String? = "Caution: This action cannot be undone."

    /// Seconds the button must be held before `action` fires.
    var holdDuration: CGFloat = 1.2
    var showsCloseButton: Bool = true
    var showsDragIndicator: Bool = true
}

/// Reuses SwiftUI's `confirmationDialog` name; the `config:` label makes it a distinct overload.
@available(iOS 26.0, *)
extension View {
    @ContentBuilder
    func confirmationDialog(
        config: HoldConfirmationConfig,
        isPresented: Binding<Bool>,
        action: @escaping () async -> Void
    ) -> some View {
        sheet(isPresented: isPresented) {
            ConfirmationDialog(config: config, action: action)
                .padding(15)
                .presentationDetents([.height(350)])
                .presentationDragIndicator(config.showsDragIndicator ? .visible : .hidden)
                // A near-transparent background lets the iOS 26 Liquid Glass sheet material show through.
                .presentationBackground(.windowBackground.opacity(0.1))
                .ignoresSafeArea(.all, edges: .bottom)
        }
    }
}

@available(iOS 26.0, *)
private struct ConfirmationDialog: View {
    var config: HoldConfirmationConfig
    var action: () async -> Void
    /// View Properties
    @State private var isHolding: Bool = false
    @State private var holdDuration: CGFloat = 0
    @State private var pulseTrigger: Bool = false
    @State private var failTrigger: Bool = false
    @State private var isScheduled: Bool = false
    @State private var isCompleted: Bool = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 15) {
            VStack(spacing: 15) {
                iconView()

                textContents()
            }
            .frame(maxHeight: .infinity)
            .padding(.top, 10)

            VStack(spacing: 10) {
                actionButton()

                if let cautionText = config.cautionText {
                    Text(cautionText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 15)
        .overlay(alignment: .topLeading) {
            if config.showsCloseButton, !isScheduled {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 20, height: 30)
                }
                .buttonStyle(.glass)
            }
        }
        .animation(.smooth(duration: 0.03, extraBounce: 0), value: isScheduled)
        // The condition closure `(old, new) -> Bool` filters haptics; `{ $1 }` fires only on
        // false -> true, e.g. on press-down but not on release.
        // `failTrigger` is a toggle, so it uses a plain `trigger:` to fire on every change.
        .sensoryFeedback(.selection, trigger: isHolding) { $1 }
        .sensoryFeedback(.selection, trigger: isScheduled) { $1 }
        .sensoryFeedback(.error, trigger: failTrigger)
        .onChange(of: isScheduled) { _, newValue in
            guard newValue else { return }
            // Unstructured Task: it is not cancelled if the sheet goes away early.
            // `.task(id: isScheduled)` would tie the work to the view's lifetime instead.
            Task {
                await action()
                withAnimation(.snappy(duration: 0.3, extraBounce: 0)) {
                    isCompleted = true
                }

                try? await Task.sleep(for: .seconds(1.8))
                dismiss()
            }
        }
        // Blocks swipe-to-dismiss mid-hold (the drag would cancel the press) and while the action runs.
        .interactiveDismissDisabled(isScheduled || isHolding)
    }

    private func actionButton() -> some View {
        HStack(spacing: 10) {
            Image(systemName: isCompleted ? "checkmark" : config.symbol)
                .opacity(isScheduled && !isCompleted ? 0 : 1)
                .overlay {
                    if isScheduled, !isCompleted {
                        ProgressView()
                            .tint(config.buttonTextColor)
                            .controlSize(.mini)
                    }
                }

            Text(
                isScheduled ? (isCompleted ? config.completedButtonText : config.processingButtonText) : (
                    isHolding ? "Keep Holding" : config.buttonText
                )
            )
        }
        .animation(.linear(duration: 0.1), value: isHolding)
        .foregroundStyle(isCompleted ? .white : config.buttonTextColor)
        .fontWeight(.medium)
        .frame(height: 48)
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity)
        .background {
            // Progress fill: `scaleEffect` from the leading edge is a render-only transform, so it
            // never re-runs layout. Clipping *after* scaling keeps the rounded capsule ends.
            let scaleX = max(min(holdDuration / config.holdDuration, 1), 0)
            Rectangle()
                .fill(config.buttonProgressTint.tertiary)
                .scaleEffect(x: scaleX, anchor: .leading)
                .clipShape(.capsule)
        }
        .background(isCompleted ? Color.green : config.tint, in: .capsule)
        .contentShape(.capsule)
        // `minimumDuration: 0` plus `onPressingChanged` turns the long press into plain
        // press-down / press-up events. The hold timing is measured separately below.
        .onLongPressGesture(minimumDuration: 0) {} onPressingChanged: { status in
            isHolding = status
            if status {
                pulseTrigger.toggle()
            }
        }
        .background {
            // Trick: the timer lives on a view that exists only while holding. Its appearance
            // starts the timer and its `onDisappear` is the release signal, so there is no
            // manual timer invalidation.
            // Gotchas: `.default` run loop mode pauses during UIKit tracking (`.common` doesn't),
            // and counting 0.01s ticks drifts. Storing a start `Date` and computing elapsed
            // time is more accurate.
            if isHolding, !isScheduled {
                Rectangle()
                    .foregroundStyle(.clear)
                    .onReceive(Timer.publish(every: 0.01, on: .current, in: .default).autoconnect()) { _ in
                        holdDuration += 0.01
                        if holdDuration >= config.holdDuration {
                            isScheduled = true
                        }
                    }
                    .onDisappear {
                        // Released early counts as a failure. Reaching `holdDuration` sets
                        // `isScheduled`, which also removes this view, so that case is guarded out.
                        guard !isScheduled else { return }
                        failTrigger.toggle()
                        withAnimation(.snappy) {
                            holdDuration = 0
                        }
                    }
            }
        }
        .failedEffect(trigger: failTrigger)
    }

    private func iconView() -> some View {
        ZStack {
            let tint = isCompleted ? Color.green : config.tint

            Circle()
                .fill(tint.opacity(0.12))
                .pulse(trigger: pulseTrigger, isActive: isHolding, tint: config.tint, duration: config.holdDuration)

            Circle()
                .fill(Color.green)
                .frame(width: 50, height: 50)
                .opacity(isCompleted ? 1 : 0)

            Image(systemName: config.symbol)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .fontWeight(.medium)
                .foregroundStyle(config.tint)
                .frame(width: 50, height: 50)
                .wiggle(isActive: isHolding && !isScheduled)
                .opacity(isCompleted ? 0 : 1)

            if isCompleted {
                Image(systemName: "checkmark")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    // iOS 26: SF Symbol "draw on" animates the stroke being drawn as it is inserted.
                    .transition(.symbolEffect(.drawOn))
            }
        }
        .frame(width: 100, height: 100)
        .overlay {
            if isCompleted {
                BurstAnimationView()
            }
        }
    }

    private func textContents() -> some View {
        VStack(spacing: 12) {
            Text(config.title)
                .font(.title.bold())
                .lineLimit(1)

            Text(config.description)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                // Lets the text take the height it needs instead of being truncated by the fixed detent.
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
    }
}

/// A concrete ViewModifier rather than a generic `extension View` method: there, the
/// keyframe closure's `content` is `PlaceholderContentView<Self>`, so the MainActor-isolated
/// closure (default isolation) captures the non-Sendable `Self.Type` and triggers a warning.
/// Here `Content` is a concrete type, so no generic metatype is captured.
private struct WiggleModifier: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            // `compositingGroup` flattens the subtree into one layer, so the rotation applies to
            // the rendered result as a whole rather than to each child separately.
            .compositingGroup()
            // `repeating:` loops the keyframes while true. When it turns false the animator can
            // stop mid-value, so the content closure forces 0 to reset the angle.
            .keyframeAnimator(initialValue: CGFloat.zero, repeating: isActive) { content, value in
                content
                    .rotationEffect(isActive ? .degrees(value) : .degrees(0))
            } keyframes: { _ in
                LinearKeyframe(-5, duration: 0.07)
                LinearKeyframe(5, duration: 0.07)
            }
    }
}

/// Concrete ViewModifier for the same Sendable reason as `WiggleModifier`.
private struct FailedEffectModifier: ViewModifier {
    let trigger: Bool

    func body(content: Content) -> some View {
        content
            .compositingGroup()
            // `trigger:` plays the keyframes once per change of `trigger`, in either direction.
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { content, value in
                content
                    .offset(x: value)
            } keyframes: { _ in
                for value in [2, -2, 3, -3, 4, -4] {
                    CubicKeyframe(CGFloat(value), duration: 0.07)
                }
            }
    }
}

private extension View {
    func wiggle(isActive: Bool) -> some View {
        modifier(WiggleModifier(isActive: isActive))
    }

    func failedEffect(trigger: Bool) -> some View {
        modifier(FailedEffectModifier(trigger: trigger))
    }

    func pulse(trigger: Bool, isActive: Bool, tint: Color, duration: CGFloat) -> some View {
        // Animating a separate background ring keeps the host view unaffected.
        background {
            Circle()
                .stroke(tint.opacity(0.25), lineWidth: 2)
                // Scoped `animation(_:body:)` (iOS 17) animates only the modifiers inside the
                // closure (here, opacity) and does not leak into the keyframed scale below.
                .animation(.linear(duration: 0.15)) {
                    $0.opacity(isActive ? 1 : 0)
                }
                .keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { content, value in
                    // Normalizes scale 1.0...1.6 to progress 0...1. The ring fades in over the
                    // first 10% (`initialOpacity`) and fades out across the whole expansion.
                    let progress = (value - 1) / 0.6
                    let opacity = 1 - progress
                    let initialOpacity = progress / 0.1

                    content
                        .opacity(initialOpacity)
                        .opacity(opacity)
                        .scaleEffect(value)
                } keyframes: { _ in
                    // `MoveKeyframe` jumps to 1.0 instantly, so each retrigger restarts from the
                    // base size instead of interpolating from the previous scale.
                    MoveKeyframe(1.0)
                    LinearKeyframe(1.0, duration: 0.1)
                    LinearKeyframe(1.6, duration: duration)
                }
        }
    }
}

/// Confetti-style burst: dots sit on a circle (polar to Cartesian via cos/sin) and fly out from the
/// center, with alternating large and small dots at different distances for depth.
private struct BurstAnimationView: View {
    @State private var phase: Phase = .idle
    var body: some View {
        let radius: CGFloat = 70
        let count = 12
        return ZStack {
            ForEach(0 ..< count, id: \.self) { index in
                let angle = Double(index) / Double(count) * 2 * .pi
                let isLarge = index.isMultiple(of: 2)
                let distance = phase == .idle ? 0 : radius * (isLarge ? 1.0 : 0.8)
                let size: CGFloat = isLarge ? 6 : 3

                Circle()
                    .fill(.green.opacity(isLarge ? 1 : 0.6))
                    .frame(width: size, height: size)
                    .opacity(phase == .exploding ? 1 : 0)
                    .offset(x: cos(angle) * distance, y: sin(angle) * distance)
            }
        }
        .onAppear(perform: animate)
    }

    private func animate() {
        // Chained phases: `.logicallyComplete` runs the completion once the animation is visually
        // done, without waiting for the spring's tail to settle.
        withAnimation(.smooth(duration: 0.65, extraBounce: 0), completionCriteria: .logicallyComplete) {
            phase = .exploding
        } completion: {
            withAnimation(.easeInOut(duration: 0.25)) {
                phase = .finished
            }
        }
    }

    private enum Phase {
        case idle, exploding, finished
    }
}

@available(iOS 26.0, *)
#Preview {
    HoldConfirmSheetDemoView()
}
