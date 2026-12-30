import SwiftUI
import ETACore

/// Sidebar section for EVE SSO login, current location and ship.
struct CharacterSection: View {
    @Environment(RouteViewModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section {
            if let character = model.auth.character {
                HStack(spacing: 10) {
                    AsyncImage(url: character.portraitURL) { image in
                        image.resizable()
                    } placeholder: {
                        Image(systemName: "person.crop.square").resizable().foregroundStyle(.tertiary)
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(character.name).font(.headline)
                        if let system = model.characterSystemName {
                            Label(system, systemImage: "location.fill")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if let ship = model.ship {
                            Label(ship.typeName, systemImage: "airplane")
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Menu {
                        Button("Log Out", role: .destructive) { model.signOut() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }

                HStack {
                    Button {
                        Task { await model.refreshCharacter() }
                    } label: {
                        Label("Use My Location", systemImage: "location")
                    }
                    .disabled(model.isRefreshingCharacter)
                    if model.isRefreshingCharacter {
                        ProgressView().controlSize(.small)
                    }
                }
                Toggle("Follow my location", isOn: $model.followLocation)
                    .help("Re-checks your location every 15 seconds and updates the route as you jump.")

                if let error = model.characterError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            } else {
                Button {
                    Task { await model.signIn() }
                } label: {
                    HStack {
                        Image(systemName: "person.badge.key")
                        Text("Log in with EVE Online")
                        if model.auth.isSigningIn { ProgressView().controlSize(.small) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(model.auth.isSigningIn)
                if model.auth.isSigningIn {
                    HStack {
                        Text("Finish logging in in your browser…")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Cancel") { model.auth.cancelSignIn() }
                            .controlSize(.small)
                    }
                }
            }

            if let error = model.auth.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Character")
        }
    }
}
