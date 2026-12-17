import SwiftUI

struct CertificatesView: View {
    @EnvironmentObject var model: HubModel
    @State private var revokeTarget: PortalCertificate?
    @State private var showExport = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !model.isSignedIn {
                    signInPrompt
                } else {
                    currentCard
                    actionsCard
                    portalListCard
                    infoCard
                }
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Certificates")
        .sheet(isPresented: $showExport) {
            ExportCertificateSheet().environmentObject(model)
        }
        .confirmationDialog(
            "Revoke certificate?",
            isPresented: revokeBinding,
            titleVisibility: .visible,
            presenting: revokeTarget
        ) { cert in
            Button("Revoke certificate", role: .destructive) {
                let serial = cert.serial
                revokeTarget = nil
                Task { await model.revokeCertificate(serial: serial) }
            }
            Button("Cancel", role: .cancel) { revokeTarget = nil }
        } message: { cert in
            Text("Revoke \(cert.machineName ?? cert.name) (serial \(shortSerial(cert.serial)))? Apps signed with this certificate stop opening. This cannot be undone.")
        }
    }

    private var revokeBinding: Binding<Bool> {
        Binding(
            get: { revokeTarget != nil },
            set: { newValue in if !newValue { revokeTarget = nil } }
        )
    }

    private var signInPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sign in first")
                .font(.headline)
            Text("Sign in with your Apple ID on the Home tab to see and manage your certificates.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .card()
    }

    private var currentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Certificate on this device", systemImage: "checkmark.seal.fill")
                .font(.headline)
            if let cert = model.certificate {
                InfoRow(label: "Serial", value: cert.serial)
                InfoRow(label: "Name", value: cert.name)
                if let machine = cert.machineName, !machine.isEmpty {
                    InfoRow(label: "Machine", value: machine)
                }
                HStack {
                    Text("Expires")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    Spacer()
                    ExpiryBadge(date: cert.expiresAt)
                }
                Text(HubModel.expiryText(cert.expiresAt))
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Text("No certificate on this device yet.")
                    .font(.subheadline.weight(.semibold))
                Text("Create a certificate to sign apps. LocalHub keeps the private key in the iOS Keychain.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .card()
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Actions")
                .font(.headline)
            Button {
                Task { await model.createCertificate() }
            } label: {
                Label("Create new certificate", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isBusy)
            Button {
                Task { await model.refreshPortalCertificates() }
            } label: {
                HStack {
                    if model.isLoadingCertificates {
                        ProgressView()
                    }
                    Label("Reload certificates from Apple", systemImage: "arrow.clockwise")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .disabled(model.isBusy || model.isLoadingCertificates)
            Button {
                showExport = true
            } label: {
                Label("Export for LiveContainer (.p12)", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .disabled(model.certificate == nil)
            Text("A free Apple ID can have 2 active certificates. If Apple says the limit is reached, revoke an old certificate below, then create a new one.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .card()
    }

    private var portalListCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Certificates on Apple")
                    .font(.headline)
                Spacer()
                if model.isLoadingCertificates {
                    ProgressView()
                }
            }
            if model.portalCertificates.isEmpty {
                Text("Tap Reload certificates from Apple to load the list. This can take about 30 seconds.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            } else {
                ForEach(model.portalCertificates) { cert in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(cert.machineName ?? cert.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            if cert.isCurrent {
                                Pill(text: "This device", color: .green)
                            }
                            Spacer(minLength: 0)
                        }
                        Text("Serial \(cert.serial)")
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        HStack {
                            ExpiryBadge(date: cert.expiresAt)
                            Spacer()
                            Button(role: .destructive) {
                                revokeTarget = cert
                            } label: {
                                Text("Revoke")
                            }
                            .buttonStyle(.bordered)
                            .disabled(model.isBusy)
                        }
                    }
                    .padding(12)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .card()
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About certificates")
                .font(.headline)
            Text("• LocalHub never revokes a certificate on its own. Revoke only when you tap Revoke and confirm.\n• A certificate is valid for 1 year. Apps signed with a free Apple ID still expire after 7 days.\n• If you revoke a certificate, apps signed with it stop opening. Create a new certificate and install the apps again.\n• The export .p12 file lets LiveContainer sign apps with the same certificate. Keep it private.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .card()
    }
}

struct ExportCertificateSheet: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var exportedURL: URL?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("LiveContainer can import this certificate to sign apps inside LiveContainer. The file is saved in the Files app under On My iPad > LocalHub > Exports.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Section("Password for the .p12 file") {
                    SecureField("Password (at least 4 characters)", text: $password)
                    Button("Create .p12 file") {
                        guard password.count >= 4 else {
                            errorText = "Use a password with at least 4 characters."
                            return
                        }
                        errorText = nil
                        if let url = model.exportCertificate(password: password) {
                            exportedURL = url
                        }
                    }
                    .disabled(model.certificate == nil)
                }
                if let url = exportedURL {
                    Section("Ready") {
                        Label(url.lastPathComponent, systemImage: "checkmark.seal.fill")
                            .foregroundColor(.green)
                        ShareLink(item: url) {
                            Label("Share .p12 file", systemImage: "square.and.arrow.up")
                        }
                        Text("In LiveContainer: Settings > Import Certificate > choose the .p12 file > enter the same password.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                if let errorText {
                    Section {
                        Text(errorText)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Export certificate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
