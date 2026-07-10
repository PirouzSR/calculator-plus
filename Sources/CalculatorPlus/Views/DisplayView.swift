import SwiftUI

/// The calculator readout: typed expression, live preview, committed result.
struct DisplayView: View {
    var model: CalculatorViewModel
    @State private var showHistory = false

    private var mainLine: String {
        if let result = model.committedResult { return result }
        if !model.expression.isEmpty { return model.expression }
        return "0"
    }

    private var topLine: String? {
        if model.justEvaluated, model.committedResult != nil {
            return model.expression + " ="
        }
        return model.previewResult
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack {
                Button {
                    showHistory.toggle()
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("History (⌘Y)")
                .keyboardShortcut("y", modifiers: .command)
                .popover(isPresented: $showHistory, arrowEdge: .bottom) {
                    HistoryView(model: model)
                }

                if !model.expression.isEmpty || model.committedResult != nil {
                    Button {
                        model.backspace()
                    } label: {
                        Image(systemName: "delete.backward")
                            .font(.system(size: 14))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Delete (⌫)")
                }
                Spacer()
                Group {
                    if let error = model.errorText {
                        Text(error)
                            .foregroundStyle(Theme.operatorOrange)
                    } else if let top = topLine {
                        Text(top)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(" ")
                    }
                }
                .font(.system(size: 15, weight: .regular))
                .lineLimit(1)
                .truncationMode(.head)
            }
            .frame(height: 20)

            Text(mainLine)
                .font(.system(size: 46, weight: .light))
                .monospacedDigit()
                .foregroundStyle(Theme.displayText)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: mainLine)
                .textSelection(.enabled)
                .accessibilityLabel("Display: \(mainLine)")

            HStack(spacing: 8) {
                if model.hasMemory {
                    Text("M")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Text(model.angleMode == .degrees ? "Deg" : "Rad")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .frame(height: 14)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }
}
