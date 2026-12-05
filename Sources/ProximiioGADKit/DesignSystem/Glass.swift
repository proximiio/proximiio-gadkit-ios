//
//  Glass.swift
//  ProximiioGADKit
//
//  The glass surface of the design, read with the Plugin API from the Figma components
//  (Button Primary Large 6902:47065, Card_Glass_1/2, toggle, Button_medium):
//
//  - effect: GLASS (Figma's Liquid Glass), radius 4 on buttons and cards, 20 on map controls
//  - fill: a diagonal gradient #E6E6E6 → clear → #E6E6E6
//  - stroke: 1.5 pt white
//  - shadow: x 0, y 3, blur 10, black 15 %
//
//  On iOS 26 and later the surface is Apple's Regular glass (`glassEffect(.regular)`) without the
//  gradient, the stroke and the shadow: "One glass for the whole app: Apple's Regular glass" (Figma
//  "Glass review: iOS 26, iOS 27 and Android", node 16349:60996, 2026-10-24). Earlier versions
//  draw the design's glass with a material.
//
import SwiftUI

/// The glass below iOS 26. On iOS 26 and later `regular`, `light` and `frosted` are Apple's Regular
/// glass; `subtle` and `row` are the same white fill on every version.
@_spi(GADApp) public enum GlassStrength {
    /// Buttons, cards and bars over the coloured backgrounds.
    case regular
    /// Button Small and chips: the gradient at 20 %.
    case light
    /// Cards and buttons over the map, and the skip panel of the journey list: frosted, nearly
    /// white, as the Figma map frames show.
    case frosted
    /// The Map / List toggle and the bottom bar over the washed journey list (RPR, T-2028): a clean
    /// white 30 %, more see-through than frosted, so the wash and the background's colour show behind.
    case subtle
    /// The rows of the journey list over the wash (RPR frame "4 · + List", 2026-12-05): white 50 %, so
    /// the wash and the background's colour show through a row.
    case row
}

struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var strength: GlassStrength = .regular
    var showsShadow = true

    /// The Figma fill: #E6E6E6 → clear → #E6E6E6, diagonal.
    private var figmaGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Palette.glassEdge, location: 0.0),
                .init(color: .white.opacity(0.01), location: 0.5),
                .init(color: Palette.glassEdge, location: 1.0),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Whether the strength is a plain white fill on every iOS version. The RPR frames of the journey
    /// list (T-2028, "4 · + List") give these surfaces a white of a set strength, which Apple's glass
    /// does not have.
    private var isPlainWhite: Bool { strength == .subtle || strength == .row }

    func body(content: Content) -> some View {
        if isPlainWhite {
            drawn(content)
        } else if #available(iOS 27, *) {
            content.glassEffect(.regular, in: shape)
        } else if #available(iOS 26, *) {
            // On iOS 26.3 the glass outside the content takes no touch: a drag on the empty part of a
            // list row did not reach its pan, and the skip panel took no tap. The shape makes the whole
            // surface take touches, as the material of iOS 17 and 18 does. iOS 27 takes the touches
            // without it, and with it the journey list of `ProximiMapView` stopped responding at its
            // start (simulators, 2026-10-27).
            content.glassEffect(.regular, in: shape).contentShape(shape)
        } else {
            drawn(content)
        }
    }

    /// The surface drawn by the package: a fill, the white border and the shadow.
    private func drawn(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    switch strength {
                    case .frosted:
                        shape.fill(.regularMaterial)
                        shape.fill(Palette.white.opacity(0.55))
                    case .regular:
                        shape.fill(.ultraThinMaterial).opacity(0.3)
                    case .light:
                        shape.fill(.ultraThinMaterial).opacity(0.2)
                    case .subtle:
                        // A clean white 30 %, no material: predictable over the washed list.
                        shape.fill(Palette.white.opacity(0.3))
                    case .row:
                        // No material: SwiftUI has no backdrop blur of a set radius, so the frame's
                        // blur 6 is not drawn.
                        shape.fill(Palette.white.opacity(0.5))
                    }
                    shape.fill(figmaGradient).opacity(gradientOpacity)
                }
            }
            .overlay(shape.strokeBorder(Palette.white, lineWidth: 1.5))
            .compositingGroup()
            // No shadow for a row: it shows through the half-transparent fill and turns the row grey
            // (iOS 18 simulator, 2026-12-05).
            .shadow(color: .black.opacity(showsShadow && strength != .row ? 0.15 : 0), radius: 5, x: 0, y: 3)
    }

    private var gradientOpacity: Double {
        switch strength {
        case .regular: 0.55
        case .light: 0.2
        case .frosted: 0.5
        case .subtle, .row: 0
        }
    }
}

extension View {
    /// The design's glass surface in `shape`.
    @_spi(GADApp) public func glassSurface<S: InsettableShape>(_ shape: S, strength: GlassStrength = .regular, shadow: Bool = true) -> some View {
        modifier(GlassSurface(shape: shape, strength: strength, showsShadow: shadow))
    }

    /// The design's glass surface with the standard 12 pt corner radius.
    @_spi(GADApp) public func glassSurface(cornerRadius: CGFloat = 12, strength: GlassStrength = .regular) -> some View {
        modifier(GlassSurface(shape: RoundedRectangle(cornerRadius: cornerRadius), strength: strength))
    }

    /// White bottom-sheet content (Figma `Overlay`, node 6902:45589): 40 pt padding, centred, or
    /// `bottomPadding` at the bottom. The sheet is as tall as its content, so long texts wrap instead
    /// of being truncated.
    func overlaySheetStyle(bottomPadding: CGFloat = 40) -> some View {
        self
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 30)
            .padding(.top, 40)
            .padding(.bottom, bottomPadding)
            .frame(maxWidth: .infinity)
            .modifier(FittedSheetHeight())
            .presentationCornerRadius(50)
            .presentationBackground(Palette.white)
    }
}

/// Sets the sheet's detent to the content's ideal height.
private struct FittedSheetHeight: ViewModifier {
    @State private var height: CGFloat = 300

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .presentationDetents([.height(height)])
    }
}
