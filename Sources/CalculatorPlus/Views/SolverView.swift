import SwiftUI

/// Equation solver pane: pseudo-LaTeX input with building blocks,
/// solved via the Wolfram|Alpha Full Results API.
struct SolverView: View {
    @Bindable var model: SolverModel
    @State private var selection: TextSelection?
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 0) {
            editor
                .frame(width: 340)
            Divider()
            results
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Equation")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            TextEditor(text: $model.input, selection: $selection)
                .font(.system(size: 15, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 90, maxHeight: 140)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 10))
                .autocorrectionDisabled()

            Text("Building Blocks")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(SolverModel.blocks) { block in
                    Button {
                        model.insert(block, selection: &selection)
                    } label: {
                        Text(block.symbol)
                            .font(.system(size: 14))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .contentShape(.rect)
                    }
                    .buttonStyle(KeyPressStyle(tint: Theme.utilityKey))
                    .help("\(block.name): \(block.snippet)")
                }
            }

            HStack {
                Button {
                    model.solve()
                } label: {
                    HStack(spacing: 6) {
                        if model.isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                        Text("Solve")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.operatorOrange)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isLoading)
                .help("Solve with Wolfram|Alpha (⌘↩)")
            }

            if let error = model.errorMessage {
                VStack(alignment: .leading, spacing: 6) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.yellow)
                    if model.appID.isEmpty {
                        Button("Open Settings…") { openSettings() }
                            .buttonStyle(.link)
                            .font(.system(size: 12))
                    }
                }
            }

            Spacer()

            if let url = model.websiteURL {
                Link(destination: url) {
                    Label("Open in Wolfram|Alpha", systemImage: "safari")
                        .font(.system(size: 11))
                }
                .foregroundStyle(.secondary)
            }
            Text("Powered by the Wolfram|Alpha Full Results API")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
    }

    private var results: some View {
        Group {
            if model.pods.isEmpty {
                ContentUnavailableView(
                    "No Results Yet",
                    systemImage: "function",
                    description: Text(model.appID.isEmpty
                        ? "Add your free Wolfram|Alpha App ID in Settings → Solver, then press Solve."
                        : "Enter an equation and press Solve (⌘↩).")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.pods) { pod in
                            PodCard(pod: pod)
                        }
                    }
                    .padding(14)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PodCard: View {
    let pod: WolframPod

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pod.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            ForEach(Array(pod.subpods.enumerated()), id: \.offset) { _, subpod in
                if let text = subpod.plaintext, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 14, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let img = subpod.img, let url = URL(string: img.src) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: CGFloat(img.width))
                    } placeholder: {
                        ProgressView()
                            .frame(width: CGFloat(img.width), height: CGFloat(img.height))
                    }
                    .padding(6)
                    .background(Color.white, in: .rect(cornerRadius: 6))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }
}
