import SwiftUI

struct RootView: View {
    @Bindable var app: AppModel

    var body: some View {
        content
            .frame(minWidth: app.mode.minContentSize.width,
                   minHeight: app.mode.minContentSize.height)
            .background(ScreenshotSupport.isActive
                        ? AnyShapeStyle(Color(red: 0.11, green: 0.11, blue: 0.13))
                        : AnyShapeStyle(Color.black.opacity(0.35)))
            .containerBackground(.ultraThinMaterial, for: .window)
            .toolbar { toolbarContent }
            .navigationTitle("Calculator+")
    }

    @ViewBuilder
    private var content: some View {
        switch app.mode {
        case .basic, .scientific:
            VStack(spacing: 0) {
                DisplayView(model: app.calculator)
                KeypadView(model: app.calculator, scientific: app.mode == .scientific)
                    .padding(3)
            }
        case .graph:
            Graph2DView(model: app.graph)
        case .surface:
            Surface3DView(model: app.surface)
        case .solver:
            SolverView(model: app.solver)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Mode", selection: $app.mode) {
                ForEach(AppModel.Mode.allCases) { mode in
                    if mode == .solver {
                        Label(mode.title, image: "WolframSpikey").tag(mode)
                    } else {
                        Label(mode.title, systemImage: mode.systemImage).tag(mode)
                    }
                }
            }
            .pickerStyle(.segmented)
            .help("Switch calculator mode (⌘1–⌘5)")
        }

        if app.mode == .basic || app.mode == .scientific {
            ToolbarItem(placement: .automatic) {
                Button {
                    app.calculator.angleMode = app.calculator.angleMode == .degrees ? .radians : .degrees
                } label: {
                    Text(app.calculator.angleMode.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 34)
                }
                .help("Switch to \(app.calculator.angleMode == .degrees ? "radians" : "degrees") (⇧⌘R)")
            }
        }
    }
}
