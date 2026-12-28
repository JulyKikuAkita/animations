//
//  TapGesture.swift
//  animation
//
//  Created on 12/27/26.
// Used in LikeParticleEffectModifier

import SwiftUI

struct CustomTapGesture: UIGestureRecognizerRepresentable {
    var space: CoordinateSpaceProtocol
    var action: (_ pint: CGPoint) -> Void
    func makeUIGestureRecognizer(context _: Context) -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer()
        recognizer.numberOfTapsRequired = 2
        return recognizer
    }

    func updateUIGestureRecognizer(
        _: UITapGestureRecognizer,
        context _: Context
    ) {}

    func handleUIGestureRecognizerAction(
        _ recognizer: UITapGestureRecognizer,
        context: Context
    ) {
        let location = recognizer.location(in: recognizer.view)
        let point = context.converter.convert(globalPoint: location, to: space)
        action(point)
    }
}
