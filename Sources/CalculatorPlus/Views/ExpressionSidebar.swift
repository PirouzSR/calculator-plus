import SwiftUI

/// Left panel of the 2D grapher: editable expression list + parameter sliders.
struct ExpressionSidebar: View {
    @Bindable var model: GraphModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Expressions")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.addItem()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Add expression")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                VStack(spacing: 1) {
                    ForEach($model.items) { $item in
                        ExpressionRow(item: $item, model: model)
                    }
                }

                if !model.freeVariables.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Parameters")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                        ForEach(model.freeVariables, id: \.self) { name in
                            ParameterSlider(name: name, value: model.sliderBinding(for: name))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Spacer(minLength: 0)

            Divider()
            HStack {
                Text("Scroll to pan · pinch or ⌥-scroll to zoom")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

private struct ExpressionRow: View {
    @Binding var item: GraphModel.Item
    var model: GraphModel
    @State private var isHovering = false

    private var parseError: String? {
        if case .failure(let error)? = model.compiled(item.text) {
            return error.errorDescription
        }
        return nil
    }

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
            .help("Change color")

            HStack(spacing: 4) {
                Text("y =")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.tertiary)
                TextField("f(x)", text: $item.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .monospaced))
                    .autocorrectionDisabled()
            }

            if parseError != nil, !item.text.isEmpty {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.yellow)
                    .help(parseError ?? "")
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isHovering ? Color.white.opacity(0.04) : .clear)
        .onHover { isHovering = $0 }
    }
}

private struct ParameterSlider: View {
    let name: String
    @Binding var value: Double

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(name)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                Spacer()
                Text(ResultFormatter.pretty(value, options: .init(maxSignificantDigits: 4, usesGrouping: false)))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: -10...10)
                .controlSize(.small)
        }
    }
}
