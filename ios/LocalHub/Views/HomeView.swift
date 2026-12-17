import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject var model: HubModel
    @Binding var selection: HubTab?
    @State private var showIPAImporter = false
    @State private var showAddSource = false
    @State private var showSetupGuide = false
    @State private var showSignIn = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerCard
                if !model.isSetupComplete {
                    setupChecklist
                }
                statusGrid
                quickActions
                activityCard
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Home")
        .fileImporter(isPresented: $showIPAImporter, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url):
                Task { await model.installImportedIPA(url: url) }
            case .failure(let error):
                model.presentError(error, title: "Could not open the file")
            }
        }
        .sheet(isPresented: $showAddSource) {
            AddSourceSheet().environmentObject(model)
        }
        .sheet(isPresented: $showSetupGuide) {
            SetupGuideView().environmentObject(model)
        }
        .sheet(isPresented: $showSignIn) {
            SignInSheet().environmentObject(model)
        }
    }

    // MARK: Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "bolt.shield.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("LocalHub")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                    Text("Your own sideloading hub")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Image(systemName: model.isSetupComplete ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundColor(.white)
                Text(model.isSetupComplete ? "Ready to install apps" : "Setup is not complete yet")
                    .font(.footnote.weight(.medium))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.18), in: Capsule())
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.25), radius: 14, y: 6)
    }

    // MARK: Setup checklist

    private var setupChecklist: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Setup")
                .font(.headline)
            setupRow(
                done: model.deviceStatus.vpnConnected,
                title: "1. Turn on the loopback VPN",
                detail: "Use LocalDevVPN if you still have it. Otherwise install WireGuard and add the SideStore config from Files."
            ) {
                VStack(alignment: .trailing, spacing: 6) {
                    Link("Get WireGuard", destination: URL(string: "https://apps.apple.com/app/wireguard/id1441195209")!)
                        .buttonStyle(.bordered)
                    Button("Save config") { model.saveWireGuardConfig() }
                        .buttonStyle(.bordered)
                }
            }
            setupRow(
                done: model.hasPairingFile,
                title: "2. Import pairing file",
                detail: "Use the Local Sideloader on your PC to create a pairing file, then import it here."
            ) {
                PairingImportButton(title: "Import")
            }
            setupRow(
                done: model.isSignedIn,
                title: "3. Sign in with Apple ID",
                detail: "LocalHub uses your Apple ID to sign apps. Your password is never stored."
            ) {
                Button("Sign in") { showSignIn = true }
                    .buttonStyle(.bordered)
            }
            setupRow(
                done: model.certificate != nil,
                title: "4. Create signing certificate",
                detail: "A free Apple ID can have 2 active certificates."
            ) {
                if model.isSignedIn {
                    Button("Create") { Task { await model.createCertificate() } }
                        .buttonStyle(.bordered)
                        .disabled(model.isBusy)
                } else {
                    Button("Certificates") { selection = .certificates }
                        .buttonStyle(.bordered)
                }
            }
            Button("Open setup guide") { showSetupGuide = true }
                .font(.footnote.weight(.semibold))
        }
        .card()
    }

    private func setupRow<Accessory: View>(
        done: Bool,
        title: String,
        detail: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundColor(done ? .green : .secondary)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 8)
            accessory()
        }
    }

    // MARK: Status cards

    private var statusGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
            deviceCard
            accountCard
            certificateCard
            libraryCard
        }
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Device", systemImage: "ipad.and.iphone")
                    .font(.headline)
                Spacer()
                StatusDot(color: model.deviceStatus.reachable ? .green : (model.deviceStatus.vpnConnected ? .orange : .red))
            }
            Text(model.deviceStatus.reachable ? "Connected" : "Not connected")
                .font(.subheadline.weight(.semibold))
            Text(model.deviceStatus.message)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(3)
            if let udid = model.deviceStatus.udid, !udid.isEmpty {
                Text(shortUDID(udid))
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            HStack(spacing: 8) {
                Button {
                    Task { await model.refreshDeviceStatus() }
                } label: {
                    if model.isCheckingDevice {
                        ProgressView()
                    } else {
                        Text("Check")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(model.isCheckingDevice)
                Button("Device") { selection = .device }
                    .buttonStyle(.bordered)
            }
        }
        .card()
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Apple ID", systemImage: "person.crop.circle.fill")
                .font(.headline)
            if model.isSignedIn, let account = model.account {
                Text(account.appleID)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let team = model.selectedTeam {
                    HStack(spacing: 6) {
                        Text(team.name)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Pill(text: team.type.displayName, color: team.isPaid ? .green : .orange)
                    }
                }
                HStack(spacing: 8) {
                    Button("Settings") { selection = .settings }
                        .buttonStyle(.bordered)
                    Button("Sign out", role: .destructive) { model.signOut() }
                        .buttonStyle(.bordered)
                }
            } else {
                Text("Not signed in")
                    .font(.subheadline.weight(.semibold))
                Text("Sign in to sign and install apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Sign in") { showSignIn = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .card()
    }

    private var certificateCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Certificate", systemImage: "checkmark.seal.fill")
                .font(.headline)
            if let cert = model.certificate {
                Text("Serial \(shortSerial(cert.serial))")
                    .font(.subheadline.weight(.semibold).monospaced())
                if let machine = cert.machineName, !machine.isEmpty {
                    Text(machine)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                ExpiryBadge(date: cert.expiresAt)
                Button("Certificates") { selection = .certificates }
                    .buttonStyle(.bordered)
            } else {
                Text("No certificate yet")
                    .font(.subheadline.weight(.semibold))
                Text("Create one to sign apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Certificates") { selection = .certificates }
                    .buttonStyle(.bordered)
            }
        }
        .card()
    }

    private var libraryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Library", systemImage: "square.grid.2x2.fill")
                .font(.headline)
            Text("\(model.apps.count) app\(model.apps.count == 1 ? "" : "s")")
                .font(.subheadline.weight(.semibold))
            Text(model.nextExpiryText)
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(spacing: 8) {
                Button("Apps") { selection = .apps }
                    .buttonStyle(.bordered)
                Button("Sources") { selection = .sources }
                    .buttonStyle(.bordered)
            }
        }
        .card()
    }

    // MARK: Quick actions

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick actions")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                QuickAction(title: "Install .ipa", icon: "plus.app.fill", tint: Theme.accent) {
                    showIPAImporter = true
                }
                QuickAction(title: "Add source", icon: "link", tint: .purple) {
                    showAddSource = true
                }
                QuickAction(title: "Refresh all", icon: "arrow.triangle.2.circlepath", tint: .orange) {
                    Task { await model.refreshAllApps() }
                }
                QuickAction(title: "Setup guide", icon: "questionmark.circle.fill", tint: .teal) {
                    showSetupGuide = true
                }
            }
            .disabled(model.isBusy)
        }
    }

    // MARK: Activity

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Activity")
                    .font(.headline)
                Spacer()
                if !model.logs.isEmpty {
                    Button("Clear") { model.clearLogs() }
                        .font(.footnote)
                }
            }
            if model.logs.isEmpty {
                Text("No activity yet.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            } else {
                ForEach(Array(model.logs.reversed().prefix(6))) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Text(Self.timeFormatter.string(from: line.date))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                        Text(line.text)
                            .font(.caption)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .card()
    }

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}

// MARK: - Sign in sheet

struct SignInSheet: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss
    @State private var appleID = UserDefaults.standard.string(forKey: "lastAppleID") ?? ""
    @State private var password = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Apple ID (email)", text: $appleID)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                } header: {
                    Text("Apple ID")
                } footer: {
                    Text("LocalHub sends your Apple ID and password directly to Apple to get a signing session. The password is not saved. If two-factor authentication is on, a code prompt appears next.")
                }
                if let errorText {
                    Section {
                        Text(errorText)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }
                Section {
                    Button("Sign in") { submit() }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .font(.headline)
                }
            }
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        let email = appleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else {
            errorText = "Enter your Apple ID and password."
            return
        }
        errorText = nil
        let pw = password
        password = ""
        dismiss()
        Task { await model.signIn(appleID: email, password: pw) }
    }
}

// MARK: - Pairing import button

struct PairingImportButton: View {
    @EnvironmentObject var model: HubModel
    var title: String = "Import pairing file"
    @State private var showImporter = false

    var body: some View {
        Button(title) { showImporter = true }
            .buttonStyle(.bordered)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item]) { result in
                switch result {
                case .success(let url):
                    Task { await model.importPairing(url: url) }
                case .failure(let error):
                    model.presentError(error, title: "Could not open the file")
                }
            }
    }
}
