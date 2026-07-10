import SwiftUI

private let podBackground = Color(red: 0.110, green: 0.110, blue: 0.133)  // #1C1C22

/// Equation solver pane: a visual equation builder (with a raw-text
/// fallback) solved via the Wolfram|Alpha Full Results API.
struct SolverView: View {
    @Bindable var model: SolverModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 0) {
            editor
                .frame(width: 380)
            Divider()
            results
        }
    }

    // MARK: - Editor column

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Equation")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Editor mode", selection: $model.editorMode) {
                    ForEach(SolverModel.EditorMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()

                Button {
                    model.clearEquation()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .help("Clear equation")
            }

            if model.editorMode == .visual {
                EquationCanvas(model: model)
            } else {
                TextEditor(text: $model.input)
                    .font(.system(size: 15, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 90, maxHeight: 130)
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 10))
                    .autocorrectionDisabled()
            }

            Text("Building Blocks")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(MathBlockKind.allCases) { kind in
                    Button {
                        if model.editorMode == .visual {
                            model.addBlock(kind)
                        } else {
                            if !model.input.isEmpty, !model.input.hasSuffix(" ") { model.input += " " }
                            model.input += kind.latexSnippet
                        }
                    } label: {
                        Text(kind.symbol)
                            .font(.system(size: 14))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .contentShape(.rect)
                    }
                    .buttonStyle(KeyPressStyle(tint: Theme.utilityKey))
                    .help(kind.name)
                }
                ForEach(SolverModel.symbols, id: \.symbol) { entry in
                    Button {
                        model.insertSymbol(entry.insert)
                    } label: {
                        Text(entry.symbol)
                            .font(.system(size: 14))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .contentShape(.rect)
                    }
                    .buttonStyle(KeyPressStyle(tint: Theme.digitKey))
                    .help(entry.symbol)
                }
            }

            Button {
                model.solve()
            } label: {
                HStack(spacing: 6) {
                    if model.isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image("WolframSpikey")
                            .resizable()
                            .frame(width: 14, height: 14)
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

            Text("Sends to Wolfram|Alpha as:")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Text(model.queryText.isEmpty ? "—" : model.queryText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .textSelection(.enabled)

            if let url = model.websiteURL {
                Link(destination: url) {
                    Label("Open in Wolfram|Alpha", systemImage: "safari")
                        .font(.system(size: 11))
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
    }

    // MARK: - Results column

    private var results: some View {
        Group {
            if model.pods.isEmpty {
                ContentUnavailableView {
                    Label("No Results Yet", image: "WolframSpikey")
                } description: {
                    Text(model.appID.isEmpty
                         ? "Add your free Wolfram|Alpha App ID in Settings → Solver, then press Solve."
                         : "Build an equation and press Solve (⌘↩).")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(model.pods.enumerated()), id: \.element.id) { index, pod in
                            PodCard(pod: pod, collapsedByDefault: index >= 4)
                        }
                    }
                    .padding(14)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Visual equation canvas

/// Horizontal strip of editable segments: text runs and structured blocks.
private struct EquationCanvas: View {
    @Bindable var model: SolverModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 5) {
                ForEach($model.segments) { $segment in
                    if segment.blockKind != nil {
                        BlockSegmentView(segment: $segment) {
                            model.removeSegment(segment.id)
                        }
                    } else {
                        TextField(model.segments.count == 1 ? "type an equation…" : "…",
                                  text: $segment.textValue)
                            .textFieldStyle(.plain)
                            .font(.system(size: 15, design: .monospaced))
                            .autocorrectionDisabled()
                            .fixedSize()
                            .frame(minWidth: 24)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
        }
        .frame(minHeight: 96, maxHeight: 130)
        .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 10))
    }
}

/// Renders one structured block with typeable slots laid out like real math.
private struct BlockSegmentView: View {
    @Binding var segment: MathSegment
    let onDelete: () -> Void
    @State private var isHovering = false

    var body: some View {
        blockBody
            .padding(4)
            .background(Color.white.opacity(isHovering ? 0.07 : 0.03), in: .rect(cornerRadius: 6))
            .overlay(alignment: .topTrailing) {
                if isHovering {
                    Button(action: onDelete) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 5, y: -5)
                    .help("Remove block")
                }
            }
            .onHover { isHovering = $0 }
    }

    private func slot(_ index: Int, size: Double = 12, minWidth: Double = 22) -> some View {
        let hints = segment.blockKind?.slotHints ?? []
        return TextField(hints.indices.contains(index) ? hints[index] : "",
                         text: $segment[slot: index])
            .textFieldStyle(.plain)
            .font(.system(size: size, design: .monospaced))
            .multilineTextAlignment(.center)
            .autocorrectionDisabled()
            .fixedSize()
            .frame(minWidth: minWidth)
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .background(Color.white.opacity(0.09), in: .rect(cornerRadius: 4))
    }

    private var fractionBar: some View {
        Rectangle().fill(Color.white.opacity(0.8)).frame(height: 1)
    }

    @ViewBuilder
    private var blockBody: some View {
        switch segment.blockKind ?? .sqrt {
        case .fraction:
            VStack(spacing: 3) {
                slot(0)
                fractionBar
                slot(1)
            }
            .fixedSize()

        case .sqrt:
            HStack(alignment: .bottom, spacing: 1) {
                Text("√").font(.system(size: 20, weight: .light))
                VStack(spacing: 1) {
                    Rectangle().fill(Color.white.opacity(0.8)).frame(height: 1)
                    slot(0)
                }
                .fixedSize()
            }

        case .nthRoot:
            HStack(alignment: .bottom, spacing: 0) {
                slot(0, size: 10, minWidth: 16)
                    .offset(y: -10)
                Text("√").font(.system(size: 20, weight: .light))
                VStack(spacing: 1) {
                    Rectangle().fill(Color.white.opacity(0.8)).frame(height: 1)
                    slot(1)
                }
                .fixedSize()
            }

        case .power:
            slot(0, size: 10, minWidth: 18)
                .offset(y: -8)

        case .subscriptScript:
            slot(0, size: 10, minWidth: 18)
                .offset(y: 8)

        case .integral:
            HStack(spacing: 3) {
                Text("∫").font(.system(size: 30, weight: .ultraLight))
                VStack(spacing: 12) {
                    slot(1, size: 10, minWidth: 16)
                    slot(0, size: 10, minWidth: 16)
                }
                slot(2, size: 13, minWidth: 44)
                Text("d").font(.system(size: 13, design: .monospaced)).italic()
                slot(3, size: 11, minWidth: 16)
            }

        case .sum, .product:
            HStack(spacing: 4) {
                VStack(spacing: 2) {
                    slot(2, size: 10, minWidth: 16)
                    Text(segment.blockKind == .sum ? "∑" : "∏")
                        .font(.system(size: 22, weight: .light))
                    HStack(spacing: 1) {
                        slot(0, size: 10, minWidth: 14)
                        Text("=").font(.system(size: 10, design: .monospaced))
                        slot(1, size: 10, minWidth: 14)
                    }
                }
                slot(3, size: 13, minWidth: 40)
            }

        case .derivative:
            HStack(spacing: 4) {
                VStack(spacing: 2) {
                    Text("d").font(.system(size: 13, design: .monospaced)).italic()
                    fractionBar
                    HStack(spacing: 1) {
                        Text("d").font(.system(size: 13, design: .monospaced)).italic()
                        slot(0, size: 11, minWidth: 14)
                    }
                }
                .fixedSize()
                slot(1, size: 13, minWidth: 44)
            }

        case .limit:
            HStack(spacing: 4) {
                VStack(spacing: 1) {
                    Text("lim").font(.system(size: 14, design: .monospaced))
                    HStack(spacing: 1) {
                        slot(0, size: 9, minWidth: 12)
                        Text("→").font(.system(size: 9))
                        slot(1, size: 9, minWidth: 12)
                    }
                }
                slot(2, size: 13, minWidth: 44)
            }

        case .matrix2x2:
            HStack(spacing: 1) {
                Text("(").font(.system(size: 34, weight: .ultraLight))
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow { slot(0); slot(1) }
                    GridRow { slot(2); slot(3) }
                }
                Text(")").font(.system(size: 34, weight: .ultraLight))
            }
        }
    }
}

// MARK: - Result pods

/// One Wolfram|Alpha pod as a dark card. Pod images are requested with a
/// matching background color, so typeset math blends into the card.
private struct PodCard: View {
    let pod: WolframPod
    var collapsedByDefault = false
    @State private var isExpanded = true

    var body: some View {
        Group {
            if collapsedByDefault {
                DisclosureGroup(isExpanded: $isExpanded) {
                    content.padding(.top, 6)
                } label: {
                    title
                }
                .disclosureGroupStyle(.automatic)
                .onAppear { isExpanded = false }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    title
                    content
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(podBackground, in: .rect(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var title: some View {
        Text(pod.title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(.secondary)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(pod.subpods.enumerated()), id: \.offset) { _, subpod in
                if let img = subpod.img, let url = URL(string: img.src) {
                    AsyncImage(url: url) { image in
                        image.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: CGFloat(img.width))
                    } placeholder: {
                        Text(subpod.plaintext ?? "Loading…")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .frame(minHeight: CGFloat(min(img.height, 60)))
                    }
                } else if let text = subpod.plaintext, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
