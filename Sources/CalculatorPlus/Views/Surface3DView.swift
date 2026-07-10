import SwiftUI
import SceneKit

/// 3D surface plotter: z = f(x, y) rendered as a height-colored SceneKit mesh.
struct Surface3DView: View {
    @Bindable var model: SurfaceModel
    @State private var mesh: SurfaceMesh?
    @State private var lines: SurfaceLines?
    @State private var meshRevision = 0

    private static let presets: [(name: String, expression: String)] = [
        ("Waves", "sin(x) cos(y)"),
        ("Ripple", "sin(√(x^2 + y^2)) / (0.3 + 0.1√(x^2 + y^2))"),
        ("Saddle", "(x^2 - y^2) / 8"),
        ("Gaussian", "4 e^(-(x^2 + y^2)/8)"),
        ("Monkey saddle", "(x^3 - 3 x y^2) / 40"),
        ("Egg crate", "sin(x) + cos(y)"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            controls
                .frame(width: 300)
            Divider()
            SurfaceSceneView(mesh: mesh, lines: lines, meshRevision: meshRevision,
                             domain: model.domain, wireframe: model.wireframe)
                .background(Theme.canvasBackground)
        }
        .task(id: "\(model.text)|\(model.domain)|\(Int(model.resolution))|\(model.showsIntersections)") {
            // Debounce rebuilds while the user types or drags sliders.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            if let built = model.buildMesh() {
                mesh = built
                lines = model.showsIntersections ? model.intersectionLines(for: built) : nil
                meshRevision += 1
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Surface")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Text("z =")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.tertiary)
                TextField("f(x, y)", text: $model.text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, design: .monospaced))
                    .autocorrectionDisabled()
            }

            if let error = model.parseError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.yellow)
            }

            Menu("Presets") {
                ForEach(Self.presets, id: \.name) { preset in
                    Button(preset.name) { model.text = preset.expression }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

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
                .help("Highlight the x = 0 and y = 0 cross-sections (white) and the z = 0 contour (orange)")

            Spacer()

            Text("Drag to orbit · scroll to zoom\n⌥-drag to roll · ⌘-drag to pan")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
    }
}

/// SceneKit host. Rebuilds the surface geometry when the mesh revision
/// changes, preserving the user's camera.
struct SurfaceSceneView: NSViewRepresentable {
    let mesh: SurfaceMesh?
    let lines: SurfaceLines?
    let meshRevision: Int
    let domain: Double
    let wireframe: Bool

    final class Coordinator {
        var surfaceNode: SCNNode?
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

        if coordinator.lastRevision != meshRevision, let mesh {
            coordinator.surfaceNode?.removeFromParentNode()
            let node = SCNNode(geometry: Self.makeGeometry(from: mesh))
            scene.rootNode.addChildNode(node)
            coordinator.surfaceNode = node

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

    /// Bright unlit polylines: coordinate-plane cross-sections in white,
    /// the z = 0 contour in Calculator-orange.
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
                                    color: NSColor(white: 0.95, alpha: 1)) {
            root.addChildNode(SCNNode(geometry: cross))
        }
        if let contour = lineGeometry(points: lines.contourPoints,
                                      indices: lines.contourIndices,
                                      color: NSColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1)) {
            root.addChildNode(SCNNode(geometry: contour))
        }
        return root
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
