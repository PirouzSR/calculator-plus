import SwiftUI
import Observation

/// Top-level app state: the active mode plus one model per mode.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    enum Mode: String, CaseIterable, Identifiable {
        case basic, scientific, graph, surface, solver

        var id: String { rawValue }

        var title: String {
            switch self {
            case .basic: return "Basic"
            case .scientific: return "Scientific"
            case .graph: return "Graph"
            case .surface: return "3D"
            case .solver: return "Solver"
            }
        }

        var systemImage: String {
            switch self {
            case .basic: return "plus.forwardslash.minus"
            case .scientific: return "x.squareroot"
            case .graph: return "chart.xyaxis.line"
            case .surface: return "rotate.3d"
            case .solver: return "wand.and.stars"
            }
        }

        var idealContentSize: CGSize {
            switch self {
            case .basic: return CGSize(width: 300, height: 480)
            case .scientific: return CGSize(width: 700, height: 480)
            case .graph, .surface: return CGSize(width: 1020, height: 660)
            case .solver: return CGSize(width: 940, height: 660)
            }
        }

        var minContentSize: CGSize {
            switch self {
            case .basic: return CGSize(width: 240, height: 380)
            case .scientific: return CGSize(width: 560, height: 400)
            case .graph, .surface: return CGSize(width: 760, height: 480)
            case .solver: return CGSize(width: 720, height: 480)
            }
        }
    }

    var mode: Mode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "appMode")
            guard oldValue != mode else { return }
            resizeWindowForMode()
        }
    }

    let calculator = CalculatorViewModel()
    let graph = GraphModel()
    let surface = SurfaceModel()
    let solver = SolverModel()

    private init() {
        mode = Mode(rawValue: UserDefaults.standard.string(forKey: "appMode") ?? "") ?? .basic
    }

    /// Animate the window toward the new mode's ideal size, keeping the
    /// top-left corner anchored (macOS convention).
    private func resizeWindowForMode() {
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) }) else {
            return
        }
        let size = mode.idealContentSize
        let newFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size
        var frame = window.frame
        frame.origin.y += frame.height - newFrameSize.height
        frame.size = newFrameSize
        window.setFrame(frame, display: true, animate: true)
    }
}
