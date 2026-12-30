import SwiftUI
import ETACore

/// Text field with type-ahead suggestions for solar system names.
struct SystemField: View {
    let title: String
    @Binding var selection: SolarSystem?
    let suggestions: (String) -> [SolarSystem]
    var onPick: () -> Void = {}

    @ViewState private var text = ""
    @ViewState private var highlighted = 0
    @FocusState private var focused: Bool

    private var matches: [SolarSystem] {
        selection == nil ? suggestions(text) : []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: $text, prompt: Text("System name"))
                .focused($focused)
                .onSubmit {
                    if let pick = matches[safe: highlighted] ?? matches.first { choose(pick) }
                }
                .onKeyPress(.downArrow) {
                    guard !matches.isEmpty else { return .ignored }
                    highlighted = min(highlighted + 1, matches.count - 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    guard !matches.isEmpty else { return .ignored }
                    highlighted = max(highlighted - 1, 0)
                    return .handled
                }
                .onChange(of: text) {
                    highlighted = 0
                    if selection?.name != text { selection = nil }
                }

            if focused && !matches.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { i, system in
                        Button { choose(system) } label: {
                            Text(system.name)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 3)
                                .padding(.horizontal, 6)
                                .background(i == highlighted ? Color.accentColor.opacity(0.25) : .clear,
                                            in: RoundedRectangle(cornerRadius: 4))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .onAppear { text = selection?.name ?? "" }
        .onChange(of: selection) {
            if let selection, selection.name != text { text = selection.name }
        }
    }

    private func choose(_ system: SolarSystem) {
        selection = system
        text = system.name
        focused = false
        onPick()
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
