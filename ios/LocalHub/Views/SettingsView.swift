import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: HubModel
    @State private var showSignIn = false
    @State private var showDeleteConfirm = false

    var body: some View {
        Form {
            accountSection
            refreshSection
            appearanceSection
            deviceSection
            dataSection
            aboutSection
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showSignIn) {
            SignInSheet().environmentObject(model)
        }
        .alert("Delete all local data?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                Task { await model.deleteAllLocalData() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the pairing file, Apple session, certificate, saved apps, sources and logs from this device. Apps already installed on the device stay, but LocalHub can no longer manage them.")
        }
    }

    @ViewBuilder
    private var accountSection: some View {
        Section {
            if model.isSignedIn, let account = model.account {
                LabeledContent("Apple ID", value: account.appleID)
                if model.teams.count > 1 {
                    Picker("Team", selection: teamBinding) {
                        ForEach(model.teams) { team in
                            Text("\(team.name) (\(team.type.displayName))").tag(team.identifier)
                        }
                    }
                } else if let team = model.selectedTeam {
                    LabeledContent("Team", value: "\(team.name) (\(team.type.displayName))")
                }
                Button("Sign out", role: .destructive) {
                    model.signOut()
                }
            } else {
                Button("Sign in with Apple ID") {
                    showSignIn = true
                }
            }
        } header: {
            Text("Account")
        } footer: {
            if model.isSignedIn {
                Text("The Apple session is kept in the iOS Keychain. Your password is never saved.")
            }
        }
    }

    private var teamBinding: Binding<String> {
        Binding(
            get: { model.selectedTeamID ?? "" },
            set: { id in
                if let team = model.teams.first(where: { $0.identifier == id }) {
                    model.selectTeam(team)
                }
            }
        )
    }

    private var refreshSection: some View {
        Section {
            Toggle("Background refresh", isOn: Binding(
                get: { model.autoRefreshEnabled },
                set: { model.setAutoRefresh($0) }
            ))
            Button("Refresh all apps now") {
                Task { await model.refreshAllApps() }
            }
            .disabled(model.isBusy || model.apps.isEmpty)
        } header: {
            Text("App refresh")
        } footer: {
            Text("iOS decides when background refresh runs. LocalDevVPN must be connected for background refresh. With WireGuard, keep LocalHub open and refresh by hand. LocalHub refreshes apps that expire within 2 days.")
        }
    }

    private var appearanceSection: some View {
        Section {
            Picker("Theme", selection: Binding(
                get: { model.appearance },
                set: { model.setAppearance($0) }
            )) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Appearance")
        }
    }

    private var deviceSection: some View {
        Section {
            LabeledContent("Pairing file", value: model.hasPairingFile ? "Imported" : "Missing")
            PairingImportButton(title: model.hasPairingFile ? "Replace pairing file" : "Import pairing file")
            LabeledContent("VPN tunnel", value: model.deviceStatus.vpnConnected ? "Connected" : "Not connected")
            Button("Save WireGuard config") { model.saveWireGuardConfig() }
        } header: {
            Text("Device")
        }
    }

    private var dataSection: some View {
        Section {
            Button("Clear activity log") {
                model.clearLogs()
            }
            .disabled(model.logs.isEmpty)
            Button("Delete all local data", role: .destructive) {
                showDeleteConfirm = true
            }
            .disabled(model.isBusy)
        } header: {
            Text("Data")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: appVersion)
            LabeledContent("Signing engine", value: "SideSign (GPL-3.0)")
            LabeledContent("Device engine", value: "minimuxer (AGPL-3.0)")
            LabeledContent("License", value: "AGPL-3.0")
            Link("SideSign on GitHub", destination: URL(string: "https://github.com/SideStore/SideSign")!)
            Link("minimuxer on GitHub", destination: URL(string: "https://github.com/SideStore/minimuxer")!)
        } header: {
            Text("About")
        } footer: {
            Text("LocalHub is an independent sideloading hub. It is not made by or connected to SideStore, AltStore, or Apple. LocalDevVPN and WireGuard are separate apps from the App Store.")
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}
