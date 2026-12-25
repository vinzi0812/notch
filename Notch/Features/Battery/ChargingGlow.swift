import AppKit

/// The light that runs from the screen's bottom left corner, up the edge and along the top, into the
/// notch when the charger is connected.
///
/// It has its own click-through window over the whole screen, which exists only while the light is
/// moving. The lit edge is drawn once and never changes; a mask that Core Animation moves along the
/// edge reveals part of it, so the app redraws nothing from frame to frame.
final class ChargingGlow {
    /// How long the light takes to reach the notch, at the standard animation speed.
    static let travelTime: TimeInterval = 1.2
    /// How far the end of the tail runs behind the front.
    static let tailTime: TimeInterval = 0.5
    /// How far the light reaches in from the edge, in points.
    static let reach: CGFloat = 44
    /// How the light rounds the corner, right at the edge. macOS doesn't report the real radius of the
    /// screen's corners, so this is a little larger than a MacBook's, and the light fills any gap.
    static let cornerRadius: CGFloat = 18
    /// How much wider the curve gets for each point further in, so the halo turns as softly as the edge.
    static let cornerSpread: CGFloat = 0.8

    private var window: NSWindow?

    /// Plays the light once on `screenFrame`, ending at `notchRect` (both in screen coordinates).
    func play(screenFrame: CGRect, notchRect: CGRect, speed: Double = 1) {
        stop()

        let window = Self.makeWindow(frame: screenFrame)
        let view = NSView(frame: CGRect(origin: .zero, size: screenFrame.size))
        view.wantsLayer = true
        window.contentView = view
        self.window = window

        let local = notchRect.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
        let path = Self.path(in: view.bounds, to: local)
        let light = Self.litEdge(in: view.bounds, upTo: local.midX, scale: window.backingScaleFactor)
        let mask = CALayer()
        mask.frame = view.bounds
        light.mask = mask
        view.layer?.addSublayer(light)
        window.orderFrontRegardless()

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak window] in
            MainActor.assumeIsolated {
                // A newer run may have replaced this window already.
                guard let self, let window, self.window === window else { return }
                self.stop()
            }
        }
        let now = CACurrentMediaTime()
        for strand in Self.strands {
            let layer = CAShapeLayer()
            layer.path = path
            layer.fillColor = nil
            layer.strokeColor = CGColor(gray: 0, alpha: strand.opacity)
            layer.lineWidth = Self.reach * 3   // wide enough to cover the halo in the corner
            // Hidden except while the animations run.
            layer.strokeEnd = 0
            layer.add(Self.run("strokeEnd", from: now + strand.frontLag / speed, speed: speed), forKey: "front")
            layer.add(Self.run("strokeStart", from: now + strand.tailLag / speed, speed: speed), forKey: "tail")
            mask.addSublayer(layer)
        }
        CATransaction.commit()
    }

    func stop() {
        window?.orderOut(nil)
        window = nil
    }

    /// Up the left edge, around the corner and along the top, ending inside the notch, which is drawn
    /// over it, so the light disappears into the notch rather than stopping beside it.
    /// Coordinates start at the bottom left, as in AppKit.
    static func path(in bounds: CGRect, to notch: CGRect, inset: CGFloat = 1) -> CGPath {
        let edges = bounds.insetBy(dx: inset, dy: inset)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: edges.minX, y: bounds.minY))
        path.addArc(
            tangent1End: CGPoint(x: edges.minX, y: edges.maxY),
            tangent2End: CGPoint(x: edges.maxX, y: edges.maxY),
            radius: cornerRadius
        )
        path.addLine(to: CGPoint(x: notch.midX, y: edges.maxY))
        return path
    }

    /// One stroke of the mask. The strokes are nested, each a little shorter than the one before at
    /// both ends, so together they fade in at the front and out along the tail.
    struct Strand {
        /// How far this strand's ends run behind the light's front, in seconds.
        let frontLag, tailLag: TimeInterval
        let opacity: CGFloat
    }

    static let strands: [Strand] = {
        let count = 20
        return (0..<count).map { index in
            let depth = Double(index) / Double(count - 1)
            return Strand(
                frontLag: 0.05 * depth,
                tailLag: tailTime - (tailTime - 0.1) * depth,
                // Stacked, the first k strands add up to k/count, so every step is the same size.
                opacity: 1 / CGFloat(count - index)
            )
        }
    }()

    /// How bright the light is at `distance` points from the edge: a thin core and a soft halo.
    static func brightness(at distance: CGFloat) -> (core: CGFloat, halo: CGFloat) {
        guard distance < reach else { return (0, 0) }
        let fade = 1 - distance / reach   // reaches exactly zero, so the halo has no visible border
        return (exp(-pow(distance / 2.5, 2)), 0.75 * exp(-distance / 12.5) * fade * fade)
    }

    /// The left and top edges fully lit. The light only varies across an edge, so each one is a
    /// single row or column of pixels, stretched; just the corner needs a picture of its own.
    private static func litEdge(in bounds: CGRect, upTo endX: CGFloat, scale: CGFloat) -> CALayer {
        // Past this the edges are straight all the way through the halo.
        let corner = (cornerRadius + (1 + cornerSpread) * reach).rounded(.up)
        let pixels = Int(corner * scale)
        func layer(_ frame: CGRect, width: Int, height: Int, distance: (CGFloat, CGFloat) -> CGFloat) -> CALayer {
            let layer = CALayer()
            layer.frame = frame
            layer.contents = image(width: width, height: height) { distance((CGFloat($0) + 0.5) / scale, (CGFloat($1) + 0.5) / scale) }
            return layer
        }
        let light = CALayer()
        light.frame = bounds
        light.addSublayer(layer(CGRect(x: 0, y: 0, width: corner, height: bounds.height - corner), width: pixels, height: 1) { x, _ in x })
        light.addSublayer(layer(CGRect(x: corner, y: bounds.height - corner, width: endX - corner, height: corner), width: 1, height: pixels) { _, y in y })
        light.addSublayer(layer(CGRect(x: 0, y: bounds.height - corner, width: corner, height: corner), width: pixels, height: pixels, distance: cornerDistance))
        return light
    }

    /// The distance to the edge near the top left corner. `x` and `y` are measured from the corner,
    /// right and down.
    ///
    /// Points at the same distance `d` form a rounded corner of radius `cornerRadius + cornerSpread * d`
    /// that starts `d` in from both edges. On the curve, that makes `d` the root of a quadratic.
    static func cornerDistance(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let growth = 1 + cornerSpread
        let straight = min(x, y)
        guard max(x, y) < cornerRadius + growth * straight else { return straight }
        let u = cornerRadius - x, v = cornerRadius - y
        let a = 2 * growth * growth - cornerSpread * cornerSpread
        let b = 2 * growth * (u + v) - 2 * cornerRadius * cornerSpread
        let c = u * u + v * v - cornerRadius * cornerRadius
        // Outside the curve the root is negative: as bright as the edge, so the corner is never dark.
        return max(0, (-b + max(0, b * b - 4 * a * c).squareRoot()) / (2 * a))
    }

    /// Draws the light pixel by pixel, from each pixel's distance to the edge.
    private static func image(width: Int, height: Int, distance: (Int, Int) -> CGFloat) -> CGImage? {
        let halo: [CGFloat] = [0.19, 0.84, 0.35], core: [CGFloat] = [0.8, 1, 0.85]
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let light = brightness(at: distance(x, y))
                let alpha = light.core + light.halo * (1 - light.core)
                for channel in 0..<3 {   // premultiplied: the core drawn over the halo
                    let value = core[channel] * light.core + halo[channel] * light.halo * (1 - light.core)
                    bytes.append(UInt8((value * 255).rounded()))
                }
                bytes.append(UInt8((alpha * 255).rounded()))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    private static func run(_ keyPath: String, from start: CFTimeInterval, speed: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = 0
        animation.toValue = 1
        animation.beginTime = start
        animation.duration = travelTime / speed
        // Gathers pace and is still moving when it reaches the notch, which then springs open.
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.75, 0.9)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        return animation
    }

    private static func makeWindow(frame: CGRect) -> NSWindow {
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        // Over the menu bar, just under the notch's own panel.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.setFrame(frame, display: false)
        return window
    }
}
