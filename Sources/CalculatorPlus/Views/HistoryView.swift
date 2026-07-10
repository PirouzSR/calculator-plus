import SwiftUI

/// Popover listing recent calculations; click to reuse a result.
struct HistoryView: View {
    var model: CalculatorViewModel

    var body: some View {
        VStack(spacing: 0) {
            if model.history.isEmpty {
                ContentUnavailableView("No History", systemImage: "clock",
                                       description: Text("Results appear here after you press ="))
                    .frame(width: 260, height: 200)
            } else {
                List {
                    ForEach(model.history) { entry in
                        Button {
                            model.recall(entry)
                        } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(entry.expression)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                                Text("= " + entry.resultPretty)
                                    .font(.system(size: 15, weight: .medium))
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)
                .frame(width: 260, height: 280)

                Divider()
                Button("Clear History", role: .destructive) {
                    model.clearHistory()
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
        }
    }
}
