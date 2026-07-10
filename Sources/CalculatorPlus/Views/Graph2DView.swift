import SwiftUI
import AppKit

/// Desmos-style 2D grapher: expression sidebar + interactive canvas.
struct Graph2DView: View {
    @Bindable var model: GraphModel
    @State private var hoverLocation: CGPoint?

    var body: some View {
        HStack(spacing: 0) {
            ExpressionSidebar(model: model)
                .frame(width: 300)
            Divider()
            canvas
        }
    }

    private var canvas: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let viewport = model.viewport
            let curves = visibleCurves()
            let variables = model.evaluationVariables

            let showsIntersections = model.showsIntersections

            ZStack(alignment: .topTrailing) {
                Canvas(opaque: true, rendersAsynchronously: false) { context, canvasSize in
                    GraphRenderer.draw(context: &context, size: canvasSize,
                                       viewport: viewport, curves: curves, variables: variables,
                                       showsIntersections: showsIntersections)
                }
                .accessibilityLabel("Graph canvas")

                GraphInteractionView(
                    onPan: { delta in model.viewport.pan(byScreenDelta: delta) },
                    onZoom: { factor, anchor in
                        model.viewport.zoom(by: factor, anchor: anchor, in: size)
                    },
                    onHover: { location in hoverLocation = location }
                )

                // Floating zoom + intersection controls.
                VStack(spacing: 8) {
                    zoomButton("plus") {
                        model.viewport.zoom(by: 1.5, anchor: CGPoint(x: size.width / 2, y: size.height / 2), in: size)
                    }
                    zoomButton("minus") {
                        model.viewport.zoom(by: 1 / 1.5, anchor: CGPoint(x: size.width / 2, y: size.height / 2), in: size)
                    }
                    zoomButton("house") { model.resetViewport() }

                    Button {
                        model.showsIntersections.toggle()
                    } label: {
                        Image(systemName: "smallcircle.filled.circle")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(model.showsIntersections ? Theme.operatorOrange : .primary)
                            .frame(width: 30, height: 30)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .help(model.showsIntersections ? "Hide intersections" : "Show intersections (roots, intercepts, curve crossings)")
                }
                .padding(12)

                if let hover = hoverLocation {
                    let point = viewport.fromScreen(hover, in: size)
                    Text("(\(coordinate(point.x)), \(coordinate(point.y)))")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .glassChip()
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(Theme.canvasBackground)
    }

    private func zoomButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 30, height: 30)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }

    private func coordinate(_ value: Double) -> String {
        ResultFormatter.pretty(value, options: .init(maxSignificantDigits: 5, usesGrouping: false))
    }

    private func visibleCurves() -> [(expr: Expr, color: Color)] {
        model.items.compactMap { item in
            guard item.isVisible, case .success(let expr)? = model.compiled(item.text) else { return nil }
            return (expr, GraphPalette.color(item.colorIndex))
        }
    }
}

/// Pure drawing routines for the 2D canvas.
enum GraphRenderer {
    static func draw(context: inout GraphicsContext, size: CGSize,
                     viewport: Viewport, curves: [(expr: Expr, color: Color)],
                     variables: [String: Double], showsIntersections: Bool = false) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.canvasBackground))
        drawGrid(context: &context, size: size, viewport: viewport)
        for curve in curves {
            drawCurve(context: &context, size: size, viewport: viewport,
                      expr: curve.expr, color: curve.color, variables: variables)
        }
        if showsIntersections {
            drawMarkers(context: &context, size: size, viewport: viewport,
                        curves: curves, variables: variables)
        }
    }

    private static func drawMarkers(context: inout GraphicsContext, size: CGSize,
                                    viewport: Viewport, curves: [(expr: Expr, color: Color)],
                                    variables: [String: Double]) {
        let markers = PointsOfInterest.find(curves: curves.map(\.expr),
                                            xRange: viewport.xRange(width: size.width),
                                            variables: variables)
        let yRange = viewport.yRange(height: size.height)
        let visible = markers.filter { yRange.contains($0.y) }
        let showLabels = visible.count <= 8
        let labelFont = Font.system(size: 10).monospacedDigit()

        for marker in visible {
            let point = viewport.toScreen((marker.x, marker.y), in: size)
            let ringColor: Color
            switch marker.kind {
            case .root(let curve), .yIntercept(let curve):
                ringColor = curves.indices.contains(curve) ? curves[curve].color : .white
            case .intersection:
                ringColor = .white
            }
            let dot = Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
            context.fill(dot, with: .color(Theme.canvasBackground))
            context.stroke(dot, with: .color(ringColor), lineWidth: 2.5)

            if showLabels {
                let label = "(\(shortCoordinate(marker.x)), \(shortCoordinate(marker.y)))"
                context.draw(Text(label).font(labelFont).foregroundStyle(.white.opacity(0.75)),
                             at: CGPoint(x: point.x + 8, y: point.y - 10), anchor: .leading)
            }
        }
    }

    private static func shortCoordinate(_ value: Double) -> String {
        // Snap near-integers so bisection results read cleanly.
        let snapped = abs(value - value.rounded()) < 1e-7 ? value.rounded() : value
        return ResultFormatter.pretty(snapped, options: .init(maxSignificantDigits: 4, usesGrouping: false))
    }

    /// Grid step of the form {1, 2, 5}×10ⁿ giving roughly `target` points spacing.
    static func niceStep(pointsPerUnit: Double, target: Double = 90) -> Double {
        let raw = target / pointsPerUnit
        let magnitude = pow(10, floor(log10(raw)))
        let mantissa = raw / magnitude
        let nice: Double = mantissa < 1.5 ? 1 : (mantissa < 3.5 ? 2 : (mantissa < 7.5 ? 5 : 10))
        return nice * magnitude
    }

    private static func drawGrid(context: inout GraphicsContext, size: CGSize, viewport: Viewport) {
        let step = niceStep(pointsPerUnit: viewport.pointsPerUnit)
        let minorDivisions: Double = (step / pow(10, floor(log10(step)))).rounded() == 2 ? 4 : 5
        let minorStep = step / minorDivisions
        let xRange = viewport.xRange(width: size.width)
        let yRange = viewport.yRange(height: size.height)

        func vertical(_ x: Double) -> Path {
            let sx = viewport.toScreen((x, 0), in: size).x
            var path = Path()
            path.move(to: CGPoint(x: sx, y: 0))
            path.addLine(to: CGPoint(x: sx, y: size.height))
            return path
        }
        func horizontal(_ y: Double) -> Path {
            let sy = viewport.toScreen((0, y), in: size).y
            var path = Path()
            path.move(to: CGPoint(x: 0, y: sy))
            path.addLine(to: CGPoint(x: size.width, y: sy))
            return path
        }

        // Minor grid.
        var x = (xRange.lowerBound / minorStep).rounded(.down) * minorStep
        while x <= xRange.upperBound {
            context.stroke(vertical(x), with: .color(.white.opacity(0.05)), lineWidth: 1)
            x += minorStep
        }
        var y = (yRange.lowerBound / minorStep).rounded(.down) * minorStep
        while y <= yRange.upperBound {
            context.stroke(horizontal(y), with: .color(.white.opacity(0.05)), lineWidth: 1)
            y += minorStep
        }

        // Major grid + labels.
        let labelFont = Font.system(size: 10).monospacedDigit()
        let axisX = min(max(viewport.toScreen((0, 0), in: size).x, 4), size.width - 4)
        let axisY = min(max(viewport.toScreen((0, 0), in: size).y, 4), size.height - 4)

        x = (xRange.lowerBound / step).rounded(.down) * step
        while x <= xRange.upperBound {
            if abs(x) > step / 2 {
                context.stroke(vertical(x), with: .color(.white.opacity(0.12)), lineWidth: 1)
                let sx = viewport.toScreen((x, 0), in: size).x
                let label = Text(axisLabel(x)).font(labelFont).foregroundStyle(.white.opacity(0.45))
                context.draw(label, at: CGPoint(x: sx, y: min(axisY + 10, size.height - 8)), anchor: .center)
            }
            x += step
        }
        y = (yRange.lowerBound / step).rounded(.down) * step
        while y <= yRange.upperBound {
            if abs(y) > step / 2 {
                context.stroke(horizontal(y), with: .color(.white.opacity(0.12)), lineWidth: 1)
                let sy = viewport.toScreen((0, y), in: size).y
                let label = Text(axisLabel(y)).font(labelFont).foregroundStyle(.white.opacity(0.45))
                context.draw(label, at: CGPoint(x: max(axisX - 14, 14), y: sy), anchor: .center)
            }
            y += step
        }

        // Axes.
        context.stroke(vertical(0), with: .color(.white.opacity(0.45)), lineWidth: 1.5)
        context.stroke(horizontal(0), with: .color(.white.opacity(0.45)), lineWidth: 1.5)
        let origin = viewport.toScreen((0, 0), in: size)
        if CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20).contains(origin) {
            context.draw(Text("0").font(labelFont).foregroundStyle(.white.opacity(0.45)),
                         at: CGPoint(x: origin.x - 8, y: origin.y + 10), anchor: .center)
        }
    }

    private static func axisLabel(_ value: Double) -> String {
        ResultFormatter.pretty(value, options: .init(maxSignificantDigits: 6, usesGrouping: false))
    }

    private static func drawCurve(context: inout GraphicsContext, size: CGSize,
                                  viewport: Viewport, expr: Expr, color: Color,
                                  variables: [String: Double]) {
        var evalContext = EvaluationContext(angleMode: .radians, variables: variables)
        let xRange = viewport.xRange(width: size.width)
        let sampleCount = max(Int(size.width / 1.5), 100)
        let dx = (xRange.upperBound - xRange.lowerBound) / Double(sampleCount)
        let yLimit = 3 * size.height

        var path = Path()
        var lastPoint: CGPoint?

        for i in 0...sampleCount {
            let x = xRange.lowerBound + Double(i) * dx
            evalContext.variables["x"] = x
            guard let y = try? Evaluator.evaluate(expr, context: evalContext), y.isFinite else {
                lastPoint = nil
                continue
            }
            var point = viewport.toScreen((x, y), in: size)
            guard point.y.isFinite else { lastPoint = nil; continue }
            point.y = min(max(point.y, -yLimit), size.height + yLimit)

            if let last = lastPoint {
                // Break across near-vertical jumps (asymptotes).
                if abs(point.y - last.y) > 2.5 * size.height {
                    lastPoint = nil
                    path.move(to: point)
                    lastPoint = point
                    continue
                }
                path.addLine(to: point)
            } else {
                path.move(to: point)
            }
            lastPoint = point
        }
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
    }
}

/// AppKit layer providing trackpad/mouse interaction:
/// two-finger scroll pans, pinch or ⌥-scroll or mouse wheel zooms, drag pans.
struct GraphInteractionView: NSViewRepresentable {
    var onPan: (CGSize) -> Void
    var onZoom: (_ factor: Double, _ anchor: CGPoint) -> Void
    var onHover: (CGPoint?) -> Void

    func makeNSView(context: Context) -> InteractionNSView {
        let view = InteractionNSView()
        view.onPan = onPan
        view.onZoom = onZoom
        view.onHover = onHover
        return view
    }

    func updateNSView(_ view: InteractionNSView, context: Context) {
        view.onPan = onPan
        view.onZoom = onZoom
        view.onHover = onHover
    }

    final class InteractionNSView: NSView {
        var onPan: ((CGSize) -> Void)?
        var onZoom: ((Double, CGPoint) -> Void)?
        var onHover: ((CGPoint?) -> Void)?

        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: bounds,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self))
        }

        private func location(of event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }

        override func scrollWheel(with event: NSEvent) {
            if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.option) {
                onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
            } else {
                let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8
                onZoom?(pow(1.003, delta), location(of: event))
            }
        }

        override func magnify(with event: NSEvent) {
            onZoom?(1 + event.magnification, location(of: event))
        }

        override func mouseDragged(with event: NSEvent) {
            onPan?(CGSize(width: event.deltaX, height: event.deltaY))
            onHover?(nil)
        }

        override func mouseMoved(with event: NSEvent) {
            onHover?(location(of: event))
        }

        override func mouseExited(with event: NSEvent) {
            onHover?(nil)
        }
    }
}
