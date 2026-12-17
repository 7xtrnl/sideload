import SwiftUI

struct SetupGuideView: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    guideCard(
                        number: 1,
                        title: "Turn on the loopback VPN",
                        text: "LocalHub connects to your device through a loopback VPN. LocalDevVPN is no longer on the App Store. If you still have it installed, open it and tap Connect. Otherwise install WireGuard (free) and add the SideStore config from the card below. Only one VPN can be active at a time.",
                        done: model.deviceStatus.vpnConnected
                    )
                    guideCard(
                        number: 2,
                        title: "Make a pairing file",
                        text: "A pairing file lets LocalHub talk to your device. Connect the device to your PC with the Local Sideloader, open Step 1, and select Create pairing file. Send the file to this iPad (AirDrop, iCloud Drive, or Files), then import it in LocalHub.",
                        done: model.hasPairingFile
                    )
                    guideCard(
                        number: 3,
                        title: "Sign in with your Apple ID",
                        text: "Use your normal Apple ID. A free Apple ID can sign apps, but each app expires after 7 days and you can have 3 apps and 2 certificates at a time. LocalHub never revokes certificates without your confirmation.",
                        done: model.isSignedIn
                    )
                    guideCard(
                        number: 4,
                        title: "Create a signing certificate",
                        text: "Open Certificates and tap Create new certificate. LocalHub keeps the certificate and private key in the iOS Keychain on this device.",
                        done: model.certificate != nil
                    )
                    guideCard(
                        number: 5,
                        title: "Install an app",
                        text: "Go to Home or Apps, tap Install .ipa, and pick an .ipa file from Files. LocalHub signs it with your certificate and installs it on this device. You can also add app sources (AltStore / SideStore JSON format) in Sources.",
                        done: !model.apps.isEmpty
                    )
                    WireGuardHelpContent()
                        .card()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Good to know")
                            .font(.headline)
                        Text("• A VPN tunnel must be connected when you install, refresh, or remove apps. With WireGuard, keep LocalHub open while it works.\n• Refresh apps before they expire. Use Refresh all or turn on background refresh in Settings.\n• LocalHub needs internet access to reach Apple servers.\n• Apps signed with a free Apple ID stop working after 7 days until you sign them again.\n• LocalHub itself also expires after 7 days. Refresh LocalHub from the Local Sideloader on your PC (Library > Refresh).")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .card()
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Setup guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func guideCard(number: Int, title: String, text: String, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(done ? Color.green : Theme.accent)
                    .frame(width: 30, height: 30)
                if done {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                } else {
                    Text("\(number)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(text)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .card()
    }
}
