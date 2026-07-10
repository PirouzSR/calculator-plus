import SwiftUI

@main
struct CalculatorPlusApp: App {
    init() {
        ScreenshotSupport.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: .shared)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 300, height: 480)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands { AppCommands() }

        Settings {
            SettingsView()
                .preferredColorScheme(.dark)
        }
    }
}

struct AppCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Section {
                ForEach(Array(AppModel.Mode.allCases.enumerated()), id: \.element) { index, mode in
                    Button(mode.title) {
                        AppModel.shared.mode = mode
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            Section {
                Button("Toggle Radians / Degrees") {
                    let calculator = AppModel.shared.calculator
                    calculator.angleMode = calculator.angleMode == .degrees ? .radians : .degrees
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        CommandGroup(after: .pasteboard) {
            Button("Copy Result") {
                let app = AppModel.shared
                guard app.mode == .basic || app.mode == .scientific,
                      let result = app.calculator.copyableResult else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result, forType: .string)
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])

            Button("Paste Expression") {
                let app = AppModel.shared
                guard app.mode == .basic || app.mode == .scientific,
                      let text = NSPasteboard.general.string(forType: .string) else { return }
                app.calculator.paste(text)
            }
            .keyboardShortcut("v", modifiers: [.command, .option])
        }

        CommandGroup(replacing: .help) {
            Link("Calculator+ on GitHub",
                 destination: URL(string: "https://github.com/pirouzsr/calculator-plus")!)
        }
    }
}

struct SettingsView: View {
    @AppStorage("maxSignificantDigits") private var maxSignificantDigits = 12
    @AppStorage("usesGrouping") private var usesGrouping = true
    @AppStorage("wolframAppID") private var wolframAppID = ""
    @State private var angleMode = AppModel.shared.calculator.angleMode

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                Form {
                    Picker("Angle unit", selection: $angleMode) {
                        Text("Degrees").tag(AngleMode.degrees)
                        Text("Radians").tag(AngleMode.radians)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: angleMode) { _, newValue in
                        AppModel.shared.calculator.angleMode = newValue
                    }

                    Stepper("Significant digits: \(maxSignificantDigits)",
                            value: $maxSignificantDigits, in: 6...15)

                    Toggle("Thousands separators", isOn: $usesGrouping)
                }
                .formStyle(.grouped)
            }

            Tab("Solver", systemImage: "wand.and.stars") {
                Form {
                    Section {
                        TextField("Wolfram|Alpha App ID", text: $wolframAppID)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))
                    } footer: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("The Solver sends your equation to the Wolfram|Alpha Full Results API. A free App ID allows 2,000 queries per month.")
                            Link("Get a free App ID at developer.wolframalpha.com",
                                 destination: URL(string: "https://developer.wolframalpha.com")!)
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
            }
        }
        .frame(width: 420, height: 240)
    }
}
