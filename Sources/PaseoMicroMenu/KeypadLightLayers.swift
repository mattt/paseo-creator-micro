import AppKit
import QuartzCore
import SwiftUI

extension LightAppearance {
    /// Whether the drawing animates the light with Core Animation, rather than drawing one moment with SwiftUI.
    ///
    /// - Parameters:
    ///   - fixedTime: The moment to draw, from `keypadLightTime`, if any.
    ///   - reduceMotion: Whether to hold the light steady.
    func animatesLayers(fixedTime: TimeInterval?, reduceMotion: Bool) -> Bool {
        fixedTime == nil && !reduceMotion && isAnimated
    }
}

/// How strongly one part of a light shows: `scale` times the light's intensity, plus `offset`.
struct LightOpacity: Hashable {
    var scale: Double
    var offset: Double = 0

    func value(_ light: TwinLight) -> Double {
        scale * light.intensity + offset
    }
}

/// One part of a light, such as a glow or an outline, that follows the light's motion.
///
/// The part draws `shape` in a color, at an opacity that follows the light's intensity.
/// A steady light, Reduce Motion, or a fixed moment from `keypadLightTime` draws the part once with SwiftUI.
/// A changing light draws the part once into Core Animation layers and animates their opacity and color,
/// so that the window server runs the animation and the app does no work for each frame.
/// The layers draw `shape` again only when the part's size, display scale, or style changes,
/// so `shape` must depend only on the color that it is given.
struct LightPart<Shape: View>: View {
    let appearance: LightAppearance
    let opacity: LightOpacity
    /// The part's color, or `nil` for the light's color.
    let tint: Color?
    /// How far the part draws outside its frame, as a blur does.
    let margin: CGFloat
    let shape: (Color) -> Shape

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.keypadLightTime) private var fixedTime

    init(
        _ appearance: LightAppearance,
        opacity: LightOpacity,
        tint: Color? = nil,
        margin: CGFloat = 0,
        @ViewBuilder shape: @escaping (Color) -> Shape
    ) {
        self.appearance = appearance
        self.opacity = opacity
        self.tint = tint
        self.margin = margin
        self.shape = shape
    }

    var body: some View {
        if appearance.animatesLayers(fixedTime: fixedTime, reduceMotion: reduceMotion) {
            LightLayerBridge(
                style: LightLayerStyle(appearance: appearance, opacity: opacity, tint: tint, margin: margin),
                mask: { AnyView(shape(.white)) },
                spot: nil
            )
        } else {
            let light = TwinLight(appearance, at: fixedTime ?? 0, reduceMotion: reduceMotion)
            shape(tint ?? light.color).opacity(opacity.value(light))
        }
    }
}

/// The bright spot of a running light, which turns around an outline.
///
/// The spot is a conic gradient, drawn once and masked by `outline`.
/// A still drawing turns the gradient in SwiftUI; a moving one turns its layer with Core Animation.
struct RunningSpot<Outline: View>: View {
    let appearance: LightAppearance
    /// The side of the square that holds the outline.
    let size: CGFloat
    let outline: Outline

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.keypadLightTime) private var fixedTime

    init(_ appearance: LightAppearance, size: CGFloat, @ViewBuilder outline: () -> Outline) {
        self.appearance = appearance
        self.size = size
        self.outline = outline()
    }

    var body: some View {
        if appearance.animatesLayers(fixedTime: fixedTime, reduceMotion: reduceMotion) {
            LightLayerBridge(
                style: LightLayerStyle(appearance: appearance, opacity: LightOpacity(scale: 1), tint: nil, margin: 0),
                mask: { AnyView(outline) },
                spot: { AnyView(gradient(Color(rgb: appearance.color))) }
            )
            .frame(width: size, height: size)
        } else {
            let light = TwinLight(appearance, at: fixedTime ?? 0, reduceMotion: reduceMotion)
            gradient(light.color)
                .rotationEffect(.degrees((light.runPosition ?? 0) * 360))
                .frame(width: size, height: size)
                .mask { outline }
                .opacity(light.intensity)
        }
    }

    /// A square large enough to cover the outline at any angle.
    private func gradient(_ color: Color) -> some View {
        Rectangle()
            .fill(AngularGradient(colors: [color.opacity(0.15), color.opacity(0.15), color], center: .center))
            .frame(width: size * 1.5, height: size * 1.5)
    }
}

/// What a light part's layers show, apart from the drawings of its shapes.
struct LightLayerStyle: Hashable {
    var appearance: LightAppearance
    var opacity: LightOpacity
    var tint: Color?
    var margin: CGFloat
}

/// Shows a light part as Core Animation layers.
private struct LightLayerBridge: NSViewRepresentable {
    let style: LightLayerStyle
    /// The part's shape, drawn in white; the layer's color shows through it.
    let mask: () -> AnyView
    /// A drawing that turns once in each period, under the mask, or `nil` for the part's color.
    let spot: (() -> AnyView)?

    @Environment(\.displayScale) private var displayScale

    func makeNSView(context: Context) -> LightLayerView {
        LightLayerView()
    }

    func updateNSView(_ view: LightLayerView, context: Context) {
        let tint = style.tint.map { $0.resolve(in: context.environment).cgColor }
        view.update(style: style, tint: tint, scale: displayScale, mask: mask, spot: spot)
    }
}

/// A view whose layers draw a light part once and animate it in the window server.
///
/// The view draws the part's shapes again only when its size, scale, or style changes,
/// and starts the animations again only when the style changes.
private final class LightLayerView: NSView {
    private let colorLayer = CALayer()
    private let maskLayer = CALayer()
    private let spotLayer = CALayer()

    private var style: LightLayerStyle?
    private var tint: CGColor?
    private var scale: CGFloat = 2
    private var mask: () -> AnyView = { AnyView(EmptyView()) }
    private var spot: (() -> AnyView)?
    /// The size, scale, and style of the last drawing of the shapes.
    private var drawn: (size: CGSize, scale: CGFloat, style: LightLayerStyle)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        colorLayer.mask = maskLayer
        colorLayer.addSublayer(spotLayer)
        layer?.addSublayer(colorLayer)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool { true }

    // The light shows; the keys and controls under it take the clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(
        style: LightLayerStyle,
        tint: CGColor?,
        scale: CGFloat,
        mask: @escaping () -> AnyView,
        spot: (() -> AnyView)?
    ) {
        let restyled = style != self.style || tint != self.tint
        self.style = style
        self.tint = tint
        self.scale = scale
        self.mask = mask
        self.spot = spot
        if restyled { startAnimations() }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let style, bounds.size.width > 0, bounds.size.height > 0 else { return }
        if let drawn, drawn.size == bounds.size, drawn.scale == scale, drawn.style == style { return }
        drawn = (bounds.size, scale, style)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        colorLayer.frame = bounds.insetBy(dx: -style.margin, dy: -style.margin)
        maskLayer.frame = colorLayer.bounds
        maskLayer.contentsScale = scale
        maskLayer.contents = image(mask().frame(width: bounds.width, height: bounds.height).padding(style.margin))
        if let spot {
            let image = image(spot())
            spotLayer.contentsScale = scale
            spotLayer.contents = image
            let side = image.map { CGFloat($0.width) / scale } ?? 0
            spotLayer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            spotLayer.position = CGPoint(x: colorLayer.bounds.midX, y: colorLayer.bounds.midY)
        } else {
            spotLayer.contents = nil
        }
        CATransaction.commit()
    }

    private func image(_ content: some View) -> CGImage? {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        return renderer.cgImage
    }

    /// Sets the layers' colors and opacity, and animates them in step with the clock,
    /// as `TwinLight` describes the light at each moment.
    private func startAnimations() {
        guard let style else { return }
        let appearance = style.appearance
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        colorLayer.removeAllAnimations()
        spotLayer.removeAllAnimations()
        let now = Date().timeIntervalSinceReferenceDate
        let current = TwinLight(appearance, at: now, reduceMotion: false)
        colorLayer.opacity = Float(style.opacity.value(current))
        colorLayer.backgroundColor = spot == nil ? tint ?? cgColor(current) : nil
        guard let period = appearance.period else { return }

        // Linear steps between 120 samples follow the cosine closely,
        // and match the color cycle exactly, because its hue changes linearly in sixths of a turn.
        let count = 120
        let samples = (0 ... count).map {
            TwinLight(appearance, at: period * Double($0) / Double(count), reduceMotion: false)
        }
        let keyTimes = (0 ... count).map { NSNumber(value: Double($0) / Double(count)) }
        let begin =
            colorLayer.convertTime(CACurrentMediaTime(), from: nil) - now.truncatingRemainder(dividingBy: period)

        func repeating(_ animation: CAPropertyAnimation) -> CAPropertyAnimation {
            animation.duration = period
            animation.repeatCount = .infinity
            animation.beginTime = begin
            animation.isRemovedOnCompletion = false
            return animation
        }

        let opacities = samples.map { style.opacity.value($0) }
        if opacities.contains(where: { $0 != opacities[0] }) {
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = opacities
            animation.keyTimes = keyTimes
            colorLayer.add(repeating(animation), forKey: "opacity")
        }
        if spot == nil, tint == nil, samples.contains(where: { $0.lightColor != samples[0].lightColor }) {
            let animation = CAKeyframeAnimation(keyPath: "backgroundColor")
            animation.values = samples.map(cgColor)
            animation.keyTimes = keyTimes
            colorLayer.add(repeating(animation), forKey: "color")
        }
        if spot != nil, case .run = appearance.motion {
            // The layers' y-axis points down, as SwiftUI's does, so a positive angle turns clockwise.
            let animation = CABasicAnimation(keyPath: "transform.rotation.z")
            animation.fromValue = 0
            animation.toValue = 2 * Double.pi
            spotLayer.add(repeating(animation), forKey: "turn")
        }
    }

    private func cgColor(_ light: TwinLight) -> CGColor {
        let color = light.lightColor
        return CGColor(
            srgbRed: CGFloat(color.red) / 255,
            green: CGFloat(color.green) / 255,
            blue: CGFloat(color.blue) / 255,
            alpha: 1
        )
    }
}
