import SwiftUI

/// The `Glass` recipe a surface asks for, so Sequoia, which has no `Glass`, can draw a material.
struct GlassSurfaceStyle {
    static let regular = GlassSurfaceStyle(isVisible: true)
    static let identity = GlassSurfaceStyle(isVisible: false)

    let isVisible: Bool
    private(set) var tint: Color?
    private(set) var isInteractive = false

    func tint(_ color: Color?) -> GlassSurfaceStyle {
        var style = self
        style.tint = color
        return style
    }

    func interactive() -> GlassSurfaceStyle {
        var style = self
        style.isInteractive = true
        return style
    }

    @available(macOS 26, *)
    var glass: Glass {
        guard isVisible else { return .identity }
        let tinted = Glass.regular.tint(tint)
        return isInteractive ? tinted.interactive() : tinted
    }
}

extension View {
    @ViewBuilder
    func glassSurface(_ style: GlassSurfaceStyle = .regular, in shape: some Shape) -> some View {
        if #available(macOS 26, *) {
            glassEffect(style.glass, in: shape)
        } else {
            background {
                if style.isVisible {
                    ZStack {
                        shape.fill(.regularMaterial)
                        if let tint = style.tint { shape.fill(tint) }
                    }
                }
            }
        }
    }
}

/// `GlassEffectContainer` where it exists; on Sequoia the material shapes need no shared pass.
struct GlassSurfaceGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
