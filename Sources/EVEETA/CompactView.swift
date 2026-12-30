import AppKit
import SwiftUI
import ETACore

/// Small, glanceable layout: travel time, arrival time, jumps, and the align / warp / gate split.
struct CompactView: View {
    @Environment(RouteViewModel.self) private var model
    let estimate: TripEstimate?
    @Binding var keepOnTop: Bool
    let expand: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let estimate {
                HStack(alignment: .lastTextBaseline) {
                    Text(DurationFormatter.string(estimate.total))
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let arrival = context.date.addingTimeInterval(estimate.total)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(arrival, format: .dateTime.hour().minute().second())
                                .font(.system(size: 20, weight: .medium, design: .rounded))
                                .monospacedDigit()
                            Text("EVE \(arrival, format: SummaryView.eveTime)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                HStack(spacing: 6) {
                    tile("Jumps", "\(estimate.jumps)")
                    tile("Align", DurationFormatter.string(estimate.totalAlign))
                    tile("Warp", DurationFormatter.string(estimate.totalWarp))
                    tile("Gates", DurationFormatter.string(estimate.totalGate))
                }
            } else if let error = model.errorMessage {
                Text(error).font(.callout).foregroundStyle(.red)
            } else if model.isCalculating || model.isLoadingSystems {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            } else {
                Text("No route yet — expand to plan one.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .opacity(model.isCalculating && estimate != nil ? 0.6 : 1)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(routeTitle)
                .font(.headline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            if model.followLocation && model.auth.character != nil {
                Image(systemName: "location.fill")
                    .font(.caption)
                    .foregroundStyle(.tint)
                    .help("Following your location")
            }
            Spacer()
            Button {
                keepOnTop.toggle()
            } label: {
                Image(systemName: keepOnTop ? "pin.fill" : "pin")
            }
            .buttonStyle(.borderless)
            .help(keepOnTop ? "Stop keeping on top" : "Keep window on top")
            Button(action: expand) {
                Image(systemName: "rectangle.expand.vertical")
            }
            .buttonStyle(.borderless)
            .help("Show full window (⇧⌘C)")
        }
    }

    private var routeTitle: String {
        guard let first = model.hops.first, let last = model.hops.last else {
            return [model.origin?.name, model.destination?.name].compactMap { $0 }.joined(separator: " → ")
        }
        return "\(first.name) → \(last.name)"
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.medium)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Floats the hosting window above other apps (including a full-screen game) when requested.
struct WindowLevel: NSViewRepresentable {
    let floating: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.level = floating ? .floating : .normal
            if floating {
                window.collectionBehavior.insert([.canJoinAllSpaces, .fullScreenAuxiliary])
            } else {
                window.collectionBehavior.remove([.canJoinAllSpaces, .fullScreenAuxiliary])
            }
        }
    }
}
