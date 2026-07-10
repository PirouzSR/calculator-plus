import SwiftUI
import SceneKit

/// 3D surface plotter: any number of z = f(x, y) surfaces rendered as
/// SceneKit meshes, with optional intersection highlighting.
struct Surface3DView: View {
    @Bindable var model: SurfaceModel
    @State private var meshes: [(item: SurfaceModel.Item, mesh: SurfaceMesh)] = []
    @State private var lines: SurfaceLines?
    @State private var meshRevision = 0

    private static let presets: [(name: String, expression: String)] = [
        ("Waves", "sin(x) cos(y)"),
        ("Ripple", "sin(√(x^2 + y^2)) / (0.3 + 0.1√(x^2 + y^2))"),
        ("Saddle", "(x^2 - y^2) / 8"),
        ("Gaussian", "4 e^(-(x^2 + y^2)/8)"),
        ("Monkey saddle", "(x^3 - 3 x y^2) / 40"),
        ("Egg crate", "sin(x) + cos(y)"),
        ("Tilted plane", "(x + y) / 4"),
    ]

    private var rebuildKey: String {
        let expressions = model.items.map { "\($0.text)|\($0.isVisible)|\($0.colorIndex)" }
            .joined(separator: "§")
        return "\(expressions)|\(model.domain)|\(Int(model.resolution))|\(model.showsIntersections)"
    }

    var body: some View {
        HStack(spacing: 0) {
            controls
                .frame(width: 300)
            Divider()
            SurfaceSceneView(meshes: meshes.map(\.mesh), lines: lines,
                             meshRevision: meshRevision,
                             domain: model.domain, wireframe: model.wireframe)
                .background(Theme.canvasBackground)
        }
        .task(id: rebuildKey) {
            // Debounce rebuilds while the user types or drags sliders.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let built = model.buildMeshes()
            meshes = built
            lines = model.showsIntersections && !built.isEmpty
                ? model.intersectionLines(for: built)
                : nil
            meshRevision += 1
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Surfaces")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    ForEach(Self.presets, id: \.name) { preset in
                        Button(preset.name) { model.addItem(text: preset.expression) }
                    }
                } label: {
                    Image(systemName: "sparkles")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Add a preset surface")

                Button {
                    model.addItem()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Add surface")
            }

            ScrollView {
                VStack(spacing: 1) {
                    ForEach($model.items) { $item in
                        SurfaceExpressionRow(item: $item, model: model)
                    }
                }
            }
            .frame(maxHeight: 170)

            VStack(spacing: 2) {
                HStack {
                    Text("Domain")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("±\(Int(model.domain))")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.domain, in: 1...20, step: 1)
                    .controlSize(.small)
            }

            VStack(spacing: 2) {
                HStack {
                    Text("Resolution")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("\(Int(model.resolution))²")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.resolution, in: 40...240, step: 10)
                    .controlSize(.small)
            }

            Toggle("Show mesh", isOn: $model.wireframe)
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Show intersections", isOn: $model.showsIntersections)
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("x = 0 / y = 0 cross-sections (white), z = 0 contours (orange), and surface–surface intersection curves (bright white)")

            Spacer()

            Text("Single surface colors by height; multiple surfaces use their swatch colors.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Drag to orbit · scroll to zoom\n⌥-drag to roll · ⌘-drag to pan")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
    }
}

/// One editable surface row: color swatch, "z =" field, visibility, delete.
private struct SurfaceExpressionRow: View {
    @Binding var item: SurfaceModel.Item
    var model: SurfaceModel
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Button {
                item.colorIndex = (item.colorIndex + 1) % GraphPalette.colors.count
            } label: {
                Circle()
                    .fill(item.isVisible ? GraphPalette.color(item.colorIndex) : Color.gray.opacity(0.4))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.plain)
            .help("Change color (used when several surfaces are shown)")

            HStack(spacing: 4) {
                Text("z =")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.tertiary)
                TextField("f(x, y)", text: $item.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .monospaced))
                    .autocorrectionDisabled()
            }

            if let error = model.parseError(for: item) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.yellow)
                    .help(error)
            }

            Button {
                item.isVisible.toggle()
            } label: {
                Image(systemName: item.isVisible ? "eye" : "eye.slash")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(item.isVisible ? "Hide" : "Show")

            Button {
                model.removeItem(item)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .opacity(isHovering ? 1 : 0)
            .help("Remove")
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 7)
        .background(isHovering ? Color.white.opacity(0.04) : .clear)
        .onHover { isHovering = $0 }
    }
}

/// SceneKit host. Rebuilds surface geometry when the mesh revision changes,
/// preserving the user's camera.
struct SurfaceSceneView: NSViewRepresentable {
    let meshes: [SurfaceMesh]
    let lines: SurfaceLines?
    let meshRevision: Int
    let domain: Double
    let wireframe: Bool

    final class Coordinator {
        var surfaceNodes: [SCNNode] = []
        var linesNode: SCNNode?
        var axesNode: SCNNode?
        var lastRevision = -1
        var lastDomain: Double = -1
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.070, green: 0.070, blue: 0.086, alpha: 1)
        view.scene = scene
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X

        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.automaticallyAdjustsZRange = true
        cameraNode.position = SCNVector3(domain * 1.7, domain * 1.2, domain * 1.7)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cameraNode)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 300
        scene.rootNode.addChildNode(ambient)

        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        let coordinator = context.coordinator
        guard let scene = view.scene else { return }

        if coordinator.lastDomain != domain {
            coordinator.axesNode?.removeFromParentNode()
            let axes = Self.makeAxes(length: domain * 1.3)
            scene.rootNode.addChildNode(axes)
            coordinator.axesNode = axes
            coordinator.lastDomain = domain
        }

        if coordinator.lastRevision != meshRevision {
            coordinator.surfaceNodes.forEach { $0.removeFromParentNode() }
            coordinator.surfaceNodes = meshes.map { mesh in
                let node = SCNNode(geometry: Self.makeGeometry(from: mesh))
                scene.rootNode.addChildNode(node)
                return node
            }

            coordinator.linesNode?.removeFromParentNode()
            coordinator.linesNode = nil
            if let lines, !lines.isEmpty {
                let linesNode = Self.makeLinesNode(from: lines)
                scene.rootNode.addChildNode(linesNode)
                coordinator.linesNode = linesNode
            }
            coordinator.lastRevision = meshRevision
        }

        view.debugOptions = wireframe ? [.showWireframe] : []
    }

    private static func makeGeometry(from mesh: SurfaceMesh) -> SCNGeometry {
        let vertices = mesh.positions.map { SCNVector3($0.x, $0.y, $0.z) }
        let normals = mesh.normals.map { SCNVector3($0.x, $0.y, $0.z) }

        let positionSource = SCNGeometrySource(vertices: vertices)
        let normalSource = SCNGeometrySource(normals: normals)
        let colorData = mesh.colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: mesh.colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD4<Float>>.stride
        )
        let element = SCNGeometryElement(indices: mesh.indices, primitiveType: .triangles)

        let geometry = SCNGeometry(sources: [positionSource, normalSource, colorSource],
                                   elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.diffuse.contents = NSColor.white
        material.specular.contents = NSColor(white: 0.35, alpha: 1)
        material.shininess = 24
        geometry.materials = [material]
        return geometry
    }

    /// Bright unlit polylines: plane cross-sections in soft white, z = 0
    /// contours in Calculator-orange, surface–surface intersections in
    /// full white (the loudest, since they're usually what you're after).
    private static func makeLinesNode(from lines: SurfaceLines) -> SCNNode {
        let root = SCNNode()

        func lineGeometry(points: [SIMD3<Float>], indices: [UInt32], color: NSColor) -> SCNGeometry? {
            guard !indices.isEmpty else { return nil }
            let vertices = points.map { SCNVector3($0.x, $0.y, $0.z) }
            let source = SCNGeometrySource(vertices: vertices)
            let element = SCNGeometryElement(indices: indices, primitiveType: .line)
            let geometry = SCNGeometry(sources: [source], elements: [element])
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.emission.contents = color
            geometry.materials = [material]
            return geometry
        }

        if let cross = lineGeometry(points: lines.crossSectionPoints,
                                    indices: lines.crossSectionIndices,
                                    color: NSColor(white: 0.75, alpha: 1)) {
            root.addChildNode(SCNNode(geometry: cross))
        }
        if let contour = lineGeometry(points: lines.contourPoints,
                                      indices: lines.contourIndices,
                                      color: NSColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1)) {
            root.addChildNode(SCNNode(geometry: contour))
        }
        if let surface = lineGeometry(points: lines.surfacePoints,
                                      indices: lines.surfaceIndices,
                                      color: NSColor.white) {
            root.addChildNode(SCNNode(geometry: surface))
        }
        return root
    }

    private static func makeAxes(length: Double) -> SCNNode {
        let root = SCNNode()
        // Math axes: x → scene X, y → scene Z, z (height) → scene Y.
        let axes: [(label: String, direction: SIMD3<Float>)] = [
            ("x", SIMD3(1, 0, 0)),
            ("y", SIMD3(0, 0, 1)),
            ("z", SIMD3(0, 1, 0)),
        ]
        for axis in axes {
            let cylinder = SCNCylinder(radius: max(length * 0.004, 0.01), height: length * 2)
            cylinder.firstMaterial?.diffuse.contents = NSColor(white: 0.55, alpha: 1)
            cylinder.firstMaterial?.lightingModel = .constant
            let node = SCNNode(geometry: cylinder)
            // SCNCylinder is built along Y; rotate into place.
            if axis.direction.x == 1 {
                node.eulerAngles.z = .pi / 2
            } else if axis.direction.z == 1 {
                node.eulerAngles.x = .pi / 2
            }
            root.addChildNode(node)

            let text = SCNText(string: axis.label, extrusionDepth: 0)
            text.font = NSFont.systemFont(ofSize: 1)
            text.firstMaterial?.diffuse.contents = NSColor(white: 0.7, alpha: 1)
            text.firstMaterial?.lightingModel = .constant
            let textNode = SCNNode(geometry: text)
            let scale = length * 0.06
            textNode.scale = SCNVector3(scale, scale, scale)
            let offset = Float(length * 1.06)
            textNode.position = SCNVector3(axis.direction.x * offset,
                                           axis.direction.y * offset,
                                           axis.direction.z * offset)
            let constraint = SCNBillboardConstraint()
            textNode.constraints = [constraint]
            root.addChildNode(textNode)
        }
        return root
    }
}
