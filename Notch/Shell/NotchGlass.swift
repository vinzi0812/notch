import SwiftUI

/// The notch's translucent surfaces: controls, widget cards and selection pills, all in one place.
///
/// These used to be Liquid Glass on macOS 26 and later. It was removed from the notch because macOS
/// draws glass in two looks, a bright one while the app is active and a flat one while it isn't,
/// and the notch is a non-activating panel: it was almost always flat, then lit up whenever
/// something made Notch the active app. Neither SwiftUI's `appearsActive` nor the window reporting
/// itself key changes that, so the notch draws the same flat surfaces on every macOS version.
///
/// Emphasized controls (Done, Join, a chosen chip) use a solid fill rather than these.
extension View {
    /// A neutral control, such as a round button.
    func glassControl<S: Shape>(in shape: S) -> some View {
        background(.white.opacity(0.15), in: shape)
    }

    /// A surface: widget cards, the selection pills.
    func glassSurface<S: Shape>(in shape: S, fallbackOpacity: Double = 0.07) -> some View {
        background(.white.opacity(fallbackOpacity), in: shape)
    }

    /// A tinted surface: the accent swatches, the smoked notch on screens without one.
    func glassTinted<S: Shape>(_ tint: Color, in shape: S) -> some View {
        background(tint, in: shape)
    }

    /// A glass button style for the Settings window, or the standard bordered one before macOS 26.
    /// Settings is an ordinary window that's active while you use it, so glass is steady there.
    @ViewBuilder
    func glassButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}
