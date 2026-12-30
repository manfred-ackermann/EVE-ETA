import SwiftUI
import ETACore

/// Computes the current trip estimate from the shared ship/travel settings.
/// Lets views outside `ContentView` (like the overlay) show the same numbers.
struct EstimateReader<Content: View>: View {
    @Environment(RouteViewModel.self) private var model
    @AppStorage("warpSpeed") private var warpSpeed = 3.0
    @AppStorage("alignTime") private var alignTime = 6.0
    @AppStorage("gateTime") private var gateTime = 15.0
    @AppStorage("subwarpSpeed") private var subwarpSpeed = 220.0
    @AppStorage("includeOriginWarp") private var includeOriginWarp = true
    @AppStorage("includeDestinationWarp") private var includeDestinationWarp = false
    @ViewBuilder let content: (TripEstimate?) -> Content

    var body: some View {
        let settings = TravelSettings(warpSpeed: max(warpSpeed, 0.1), alignTime: max(alignTime, 0),
                                      gateTime: max(gateTime, 0), subwarpSpeed: max(subwarpSpeed, 1),
                                      includeOriginWarp: includeOriginWarp,
                                      includeDestinationWarp: includeDestinationWarp)
        content(model.hops.isEmpty ? nil : ETACalculator.estimate(hops: model.hops, settings: settings))
    }
}

/// Thin HUD strip designed to sit directly under the game's Route panel, which already shows
/// jumps, current system and destination — so this only adds what the game doesn't: the ETA.
struct OverlayView: View {
    @Environment(RouteViewModel.self) private var model
    @Environment(OverlayController.self) private var overlay

    private let accent = Color(red: 0.42, green: 0.84, blue: 1.0)
    private let label = Color(white: 0.62)

    var body: some View {
        EstimateReader { estimate in
            VStack(alignment: .leading, spacing: 0) {
                if !overlay.isLocked {
                    controls
                    Divider().overlay(Color.white.opacity(0.1))
                }
                content(estimate)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .allowsHitTesting(false)   // so the whole strip can be dragged when unlocked
            }
            .frame(width: overlay.width, alignment: .leading)
            .background {
                ZStack {
                    Color(red: 0.04, green: 0.05, blue: 0.06).opacity(overlay.opacity)
                    if !overlay.isLocked { WindowDragArea() }
                }
            }
            .overlay {
                Rectangle().strokeBorder(Color.white.opacity(overlay.isLocked ? 0.1 : 0.3), lineWidth: 1)
            }
            .foregroundStyle(Color(white: 0.92))
            .shadow(color: .black.opacity(0.9), radius: 0.5)
            .environment(\.colorScheme, .dark)
            .fixedSize()
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ estimate: TripEstimate?) -> some View {
        if let estimate {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                    Text("ETA")
                        .font(.system(size: 13, weight: .semibold))
                    Text(DurationFormatter.string(estimate.total))
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let arrival = context.date.addingTimeInterval(estimate.total)
                        HStack(spacing: 4) {
                            Text(arrival, format: .dateTime.hour().minute())
                            Text("· EVE \(arrival, format: SummaryView.eveTime)")
                                .foregroundStyle(label)
                        }
                        .font(.system(size: 12))
                        .monospacedDigit()
                    }
                }
                HStack(spacing: 0) {
                    part("ALIGN", estimate.totalAlign)
                    part("WARP", estimate.totalWarp)
                    part("GATES", estimate.totalGate)
                }
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "timer").foregroundStyle(accent)
                Text(model.isCalculating ? "Plotting route…" : (model.errorMessage ?? "No route set in EVE ETA"))
                    .foregroundStyle(label)
                    .lineLimit(1)
            }
            .font(.system(size: 12))
        }
    }

    private func part(_ title: String, _ seconds: Double) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .tracking(1)
                .foregroundStyle(label)
            Text(DurationFormatter.string(seconds))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Controls (only while unlocked)

    private var controls: some View {
        HStack(spacing: 10) {
            Text("EVE ETA · drag to place")
                .font(.system(size: 9, weight: .semibold))
                .tracking(1)
                .foregroundStyle(label)
                .allowsHitTesting(false)
            Spacer()
            Menu {
                Section("Width") {
                    ForEach(OverlayController.widthChoices, id: \.self) { value in
                        Toggle("\(Int(value)) pt", isOn: Binding(
                            get: { overlay.width == value },
                            set: { if $0 { overlay.width = value } }))
                    }
                }
                Section("Background") {
                    ForEach([0.3, 0.45, 0.6, 0.75, 0.9], id: \.self) { value in
                        Toggle("\(Int(value * 100))%", isOn: Binding(
                            get: { abs(overlay.opacity - value) < 0.01 },
                            set: { if $0 { overlay.opacity = value } }))
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Width and background")

            Button {
                overlay.isLocked = true
            } label: {
                Image(systemName: "lock.open")
            }
            .help("Lock: make the overlay click-through (\(OverlayController.lockShortcut) to unlock)")

            Button {
                overlay.isVisible = false
            } label: {
                Image(systemName: "xmark")
            }
            .help("Hide overlay (\(OverlayController.toggleShortcut))")
        }
        .buttonStyle(.borderless)
        .font(.system(size: 10))
        .foregroundStyle(Color(white: 0.8))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }
}
