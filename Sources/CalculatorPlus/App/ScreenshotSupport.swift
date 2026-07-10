import SwiftUI
import AppKit
import SceneKit

/// Debug-only helper: `Calculator+ --screenshot-dir <path>` cycles through
/// every mode and writes a PNG of the window for each (used to produce the
/// README screenshots). No-op in normal launches.
enum ScreenshotSupport {
    /// True while running in screenshot mode. Views swap translucent window
    /// materials for solid fills, since materials don't rasterize offscreen.
    @MainActor private(set) static var isActive = false

    @MainActor static func runIfRequested() {
        let arguments = CommandLine.arguments
        guard let flagIndex = arguments.firstIndex(of: "--screenshot-dir"),
              arguments.indices.contains(flagIndex + 1) else { return }
        isActive = true
        let directory = URL(fileURLWithPath: arguments[flagIndex + 1], isDirectory: true)

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            let app = AppModel.shared

            // Snapshot persisted state so demo staging doesn't clobber the
            // user's real equations.
            let preservedKeys = ["graphItems", "graphSliders", "graphViewport",
                                 "graphShowsIntersections", "surfaceItems",
                                 "surfaceShowsIntersections", "solverSegments",
                                 "solverInput", "solverEditorMode", "appMode"]
            let defaults = UserDefaults.standard
            let preserved = preservedKeys.reduce(into: [String: Any]()) { result, key in
                result[key] = defaults.object(forKey: key)
            }

            // Stage representative demo content.
            app.graph.showsIntersections = true
            app.surface.showsIntersections = true
            app.surface.items = [
                SurfaceModel.Item(text: "sin(x) cos(y)", colorIndex: 0),
                SurfaceModel.Item(text: "(x^2 - y^2) / 12", colorIndex: 1),
            ]
            var power = MathSegment.block(.power)
            power.slots = [[.text("2")]]
            app.solver.editorMode = .visual
            app.solver.segments = [.text("solve x"), power, .text("− 5x + 6 = 0")]

            for mode in AppModel.Mode.allCases {
                app.mode = mode
                try? await Task.sleep(for: .seconds(2.0))
                capture(to: directory.appendingPathComponent("\(mode.rawValue).png"))
            }

            for key in preservedKeys {
                if let value = preserved[key] {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
            NSApp.terminate(nil)
        }
    }

    @MainActor
    private static func capture(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) }),
              let view = window.contentView?.superview ?? window.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)

        // Metal-backed SceneKit layers come out black from cacheDisplay;
        // composite their real renderer snapshots on top.
        let sceneViews = descendants(of: view).compactMap { $0 as? SCNView }
        if !sceneViews.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            if let context = NSGraphicsContext(bitmapImageRep: bitmap) {
                NSGraphicsContext.current = context
                for sceneView in sceneViews {
                    let snapshot = sceneView.snapshot()
                    let frame = sceneView.convert(sceneView.bounds, to: view)
                    snapshot.draw(in: frame)
                }
                context.flushGraphics()
            }
            NSGraphicsContext.restoreGraphicsState()
        }

        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: url)
    }

    private static func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants(of:))
    }
}
