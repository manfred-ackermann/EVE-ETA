import SwiftUI
import ETACore

struct ContentView: View {
    @Environment(RouteViewModel.self) private var model
    @Environment(OverlayController.self) private var overlay

    @AppStorage("warpSpeed") private var warpSpeed = 3.0
    @AppStorage("alignTime") private var alignTime = 6.0
    @AppStorage("gateTime") private var gateTime = 15.0
    @AppStorage("subwarpSpeed") private var subwarpSpeed = 220.0
    @AppStorage("includeOriginWarp") private var includeOriginWarp = true
    @AppStorage("includeDestinationWarp") private var includeDestinationWarp = false
    /// Last ship type whose hull stats were applied, so re-polling the same ship
    /// doesn't overwrite values you've tuned for your fit.
    @AppStorage("lastAppliedShipTypeID") private var lastAppliedShipTypeID = 0
    @AppStorage("compactMode") private var compact = false
    @AppStorage("compactKeepOnTop") private var keepOnTop = false
    @AppStorage("shipSectionExpanded") private var shipExpanded = false
    @AppStorage("travelSectionExpanded") private var travelExpanded = false

    private var settings: TravelSettings {
        TravelSettings(warpSpeed: max(warpSpeed, 0.1), alignTime: max(alignTime, 0),
                       gateTime: max(gateTime, 0), subwarpSpeed: max(subwarpSpeed, 1),
                       includeOriginWarp: includeOriginWarp, includeDestinationWarp: includeDestinationWarp)
    }

    private var estimate: TripEstimate? {
        model.hops.isEmpty ? nil : ETACalculator.estimate(hops: model.hops, settings: settings)
    }

    var body: some View {
        Group {
            if compact {
                CompactView(estimate: estimate, keepOnTop: $keepOnTop) { compact = false }
                    .frame(width: 360)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                NavigationSplitView {
                    sidebar
                        .navigationSplitViewColumnWidth(min: 290, ideal: 310, max: 380)
                } detail: {
                    detail
                }
                .frame(minWidth: 1060, minHeight: 600)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Toggle(isOn: Binding(get: { overlay.isVisible }, set: { overlay.isVisible = $0 })) {
                            Label("Overlay", systemImage: "rectangle.on.rectangle")
                        }
                        .help("Show a floating ETA strip over the game (\(OverlayController.toggleShortcut) works in game)")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            compact = true
                        } label: {
                            Label("Compact", systemImage: "rectangle.compress.vertical")
                        }
                        .help("Compact mode: just the travel time and ETA (⇧⌘C)")
                    }
                }
            }
        }
        .background(WindowLevel(floating: compact && keepOnTop))
        .task { await model.loadSystems() }
        .onChange(of: model.ship) {
            if let ship = model.ship, ship.typeID != lastAppliedShipTypeID { apply(ship) }
        }
    }

    private func apply(_ ship: ShipStats) {
        warpSpeed = (ship.warpSpeed * 100).rounded() / 100
        alignTime = (ship.alignTime * 10).rounded() / 10
        subwarpSpeed = ship.maxVelocity.rounded()
        lastAppliedShipTypeID = ship.typeID
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        @Bindable var model = model
        return Form {
            CharacterSection()

            Section("Route") {
                if model.isLoadingSystems {
                    ProgressView("Loading systems…").controlSize(.small)
                }
                SystemField(title: "From", selection: $model.origin,
                            suggestions: { model.suggestions(for: $0) },
                            onPick: { model.originPickedManually() })
                if let start = model.startDescription {
                    Label(start, systemImage: "scope")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                SystemField(title: "To", selection: $model.destination,
                            suggestions: { model.suggestions(for: $0) },
                            onPick: {})
                Picker("Route", selection: $model.flag) {
                    ForEach(RouteFlag.allCases) { Text($0.label).tag($0) }
                }
                HStack {
                    Button {
                        model.swap()
                    } label: {
                        Label("Swap", systemImage: "arrow.up.arrow.down")
                    }
                    .disabled(model.origin == nil && model.destination == nil)
                    Spacer()
                    if model.isCalculating {
                        ProgressView().controlSize(.small)
                    }
                }
                if model.auth.character != nil {
                    HStack {
                        Button {
                            Task { await model.setInGameDestination() }
                        } label: {
                            Label("Set Destination in EVE", systemImage: "scope")
                        }
                        .disabled(model.destination == nil || model.isSettingWaypoint)
                        .help("Sets \(model.destination?.name ?? "the destination") as your in-game autopilot destination, replacing existing waypoints")
                        if model.isSettingWaypoint { ProgressView().controlSize(.small) }
                    }
                    if let message = model.waypointMessage {
                        Label(message.text, systemImage: message.isError ? "exclamationmark.triangle" : "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(message.isError ? .red : .green)
                    }
                }
            }

            Section {
                if !shipExpanded {
                    collapsedSummary(shipSummary, isExpanded: $shipExpanded)
                } else {
                if let ship = model.ship {
                    LabeledContent("Current ship") {
                        HStack(spacing: 6) {
                            Text(ship.typeName)
                            Button("Use hull stats") { apply(ship) }
                                .controlSize(.small)
                                .help("Base: \(ship.warpSpeed.formatted()) AU/s, \(String(format: "%.1f", ship.alignTime)) s align, \(Int(ship.maxVelocity)) m/s")
                        }
                    }
                }
                Menu("Load preset…") {
                    ForEach(ShipPreset.all) { preset in
                        Button("\(preset.name)  —  \(preset.warpSpeed.formatted()) AU/s, \(preset.alignTime.formatted())s align") {
                            warpSpeed = preset.warpSpeed
                            alignTime = preset.alignTime
                            subwarpSpeed = preset.subwarpSpeed
                        }
                    }
                }
                numberRow("Warp speed", value: $warpSpeed, unit: "AU/s", step: 0.1)
                numberRow("Align time", value: $alignTime, unit: "s", step: 0.5)
                numberRow("Max velocity", value: $subwarpSpeed, unit: "m/s", step: 10)
                }
            } header: {
                collapsibleHeader("Ship", isExpanded: $shipExpanded)
            } footer: {
                if shipExpanded {
                Text("Hull stats are unfitted base values. For accuracy, use the numbers from your fitting window (skills and modules change them). The game rounds align time up to the next full second.")
                    .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                if travelExpanded {
                    numberRow("Avg. gate time", value: $gateTime, unit: "s", step: 1)
                    Toggle("Warp to first gate", isOn: $includeOriginWarp)
                    Toggle("Warp to star on arrival", isOn: $includeDestinationWarp)
                } else {
                    collapsedSummary(travelSummary, isExpanded: $travelExpanded)
                }
            } header: {
                collapsibleHeader("Travel", isExpanded: $travelExpanded)
            } footer: {
                if travelExpanded {
                Text("Gate time: from landing on a gate until you're loaded in the next system and can align again (jump + session change). The first warp starts from your station or arrival gate when logged in, otherwise from the system's star.")
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var shipSummary: String {
        let name = model.ship.map { "\($0.typeName) · " } ?? ""
        return "\(name)\(warpSpeed.formatted()) AU/s · \(alignTime.formatted()) s align · \(Int(subwarpSpeed)) m/s"
    }

    private var travelSummary: String {
        var parts = ["\(gateTime.formatted()) s per gate"]
        if includeOriginWarp { parts.append("first-gate warp") }
        if includeDestinationWarp { parts.append("star warp") }
        return parts.joined(separator: " · ")
    }

    private func collapsibleHeader(_ title: String, isExpanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { isExpanded.wrappedValue.toggle() }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isExpanded.wrappedValue ? "Collapse" : "Expand")
    }

    private func collapsedSummary(_ text: String, isExpanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { isExpanded.wrappedValue = true }
        } label: {
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func numberRow(_ title: String, value: Binding<Double>, unit: String, step: Double) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                Text(unit).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
                Stepper(title, value: value, in: 0...10_000, step: step).labelsHidden()
            }
        }
    }

    private func recalc() {
        Task { await model.calculate() }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        if let error = model.errorMessage {
            ContentUnavailableView {
                Label("Something went wrong", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { recalc() }.disabled(!model.canCalculate)
            }
        } else if model.hops.isEmpty {
            if model.isCalculating {
                ProgressView("Plotting route…")
            } else {
                ContentUnavailableView("Plan a route", systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                                       description: Text("Pick where you are and where you're going."))
            }
        } else if let estimate {
            VStack(spacing: 0) {
                SummaryView(estimate: estimate, origin: model.hops.first?.name ?? "",
                            destination: model.hops.last?.name ?? "")
                    .padding()
                Divider()
                LegTable(legs: estimate.legs)
            }
            .opacity(model.isCalculating ? 0.5 : 1)
        }
    }
}

// MARK: - Summary

struct SummaryView: View {
    /// EVE server time is UTC.
    static let eveTime = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: TimeZone(identifier: "UTC")!)

    let estimate: TripEstimate
    let origin: String
    let destination: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(origin)  →  \(destination)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text(DurationFormatter.string(estimate.total))
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Arrive at")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text(context.date.addingTimeInterval(estimate.total), format: .dateTime.hour().minute().second())
                            .font(.system(size: 30, weight: .medium, design: .rounded))
                            .monospacedDigit()
                        Text("EVE time \(context.date.addingTimeInterval(estimate.total), format: Self.eveTime)")
                            .monospacedDigit()
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 10) {
                Stat(title: "Jumps", value: "\(estimate.jumps)")
                Stat(title: "Distance", value: DistanceFormatter.string(estimate.totalDistance))
                Stat(title: "Aligning", value: DurationFormatter.string(estimate.totalAlign))
                Stat(title: "In warp", value: DurationFormatter.string(estimate.totalWarp))
                Stat(title: "At gates", value: DurationFormatter.string(estimate.totalGate))
            }
        }
    }
}

struct Stat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.medium)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Table

struct LegTable: View {
    let legs: [LegTiming]

    var body: some View {
        Table(legs) {
            TableColumn("#") { leg in
                Text("\(leg.hop.index)").monospacedDigit().foregroundStyle(.secondary)
            }
            .width(24)
            TableColumn("System") { leg in
                HStack(spacing: 6) {
                    Text(String(format: "%.1f", leg.hop.displaySecurity))
                        .monospacedDigit()
                        .foregroundStyle(SecurityColor.color(for: leg.hop.displaySecurity))
                        .frame(width: 30, alignment: .trailing)
                    Text(leg.hop.name)
                }
            }
            .width(min: 110, ideal: 140)
            TableColumn("Warp") { leg in
                Text(leg.warpDistance.map(DistanceFormatter.string) ?? "—")
                    .monospacedDigit()
            }
            .width(min: 70, ideal: 80)
            TableColumn("Align") { leg in timeCell(leg.align) }.width(min: 44, ideal: 56)
            TableColumn("In warp") { leg in timeCell(leg.warp) }.width(min: 50, ideal: 64)
            TableColumn("Gate") { leg in timeCell(leg.gate) }.width(min: 44, ideal: 56)
            TableColumn("Leg") { leg in timeCell(leg.total).fontWeight(.medium) }.width(min: 56, ideal: 70)
            TableColumn("Elapsed") { leg in
                Text(DurationFormatter.string(leg.cumulative)).monospacedDigit()
            }
            .width(min: 70, ideal: 90)
        }
    }

    private func timeCell(_ seconds: Double) -> Text {
        seconds > 0 ? Text(DurationFormatter.string(seconds)).monospacedDigit() : Text("—").foregroundStyle(.tertiary)
    }
}

enum SecurityColor {
    static func color(for sec: Double) -> Color {
        switch sec {
        case 0.95...: return Color(red: 0.18, green: 0.45, blue: 0.94)
        case 0.85...: return Color(red: 0.24, green: 0.62, blue: 0.95)
        case 0.75...: return Color(red: 0.29, green: 0.81, blue: 0.95)
        case 0.65...: return Color(red: 0.38, green: 0.86, blue: 0.65)
        case 0.55...: return Color(red: 0.44, green: 0.89, blue: 0.29)
        case 0.45...: return Color(red: 0.93, green: 0.95, blue: 0.20)
        case 0.35...: return Color(red: 0.84, green: 0.47, blue: 0.11)
        case 0.25...: return Color(red: 0.94, green: 0.37, blue: 0.06)
        case 0.15...: return Color(red: 0.84, green: 0.19, blue: 0.02)
        case 0.05...: return Color(red: 0.74, green: 0.07, blue: 0.11)
        default: return Color(red: 0.55, green: 0.18, blue: 0.40)
        }
    }
}
