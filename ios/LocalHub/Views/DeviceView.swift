import SwiftUI

struct DeviceView: View {
    @EnvironmentObject var model: HubModel
    @State private var peerIP = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                statusCard
                pairingCard
                vpnCard
                advancedCard
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Device")
        .onAppear {
            peerIP = DeviceService.shared.overridePeerIP
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Connection", systemImage: "ipad.and.iphone")
                    .font(.headline)
                Spacer()
                StatusDot(
                    color: model.deviceStatus.reachable ? .green : (model.deviceStatus.vpnConnected ? .orange : .red),
                    size: 12
                )
            }
            Text(model.deviceStatus.reachable ? "Device connected" : "Device not connected")
                .font(.subheadline.weight(.semibold))
            Text(model.deviceStatus.message)
                .font(.footnote)
                .foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                InfoRow(label: "LocalDevVPN tunnel", value: model.deviceStatus.vpnConnected ? "Connected" : "Not connected")
                InfoRow(label: "Device reachable", value: model.deviceStatus.reachable ? "Yes" : "No")
                InfoRow(label: "Pairing file", value: model.hasPairingFile ? "Imported" : "Missing")
                InfoRow(label: "Tunnel", value: DeviceService.shared.connectionSummary)
            }
            if let udid = model.deviceStatus.udid, !udid.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("UDID")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(udid)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 10) {
                Button {
                    Task { await model.refreshDeviceStatus() }
                } label: {
                    if model.isCheckingDevice {
                        ProgressView()
                    } else {
                        Label("Check connection", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isCheckingDevice)
                Button("Reconnect") {
                    Task { await model.reconnectDevice() }
                }
                .buttonStyle(.bordered)
                .disabled(model.isBusy)
            }
        }
        .card()
    }

    private var pairingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Pairing file", systemImage: "key.fill")
                .font(.headline)
            Text(model.hasPairingFile ? "A pairing file is saved on this device." : "No pairing file yet.")
                .font(.subheadline.weight(.semibold))
            Text("Make a pairing file on a computer with iloader, AltServer, or JitterbugPair. Send it to this device, then import it here. LocalHub accepts lockdown pairing files and remote pairing files.")
                .font(.footnote)
                .foregroundColor(.secondary)
            PairingImportButton(title: model.hasPairingFile ? "Replace pairing file" : "Import pairing file")
        }
        .card()
    }

    private var vpnCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("LocalDevVPN", systemImage: "lock.shield.fill")
                .font(.headline)
            Text("LocalHub uses LocalDevVPN to reach this device. LocalDevVPN is a free app from the App Store.")
                .font(.footnote)
                .foregroundColor(.secondary)
            Text("1. Install LocalDevVPN from the App Store.\n2. Open LocalDevVPN and tap Connect.\n3. Allow the VPN configuration when iOS asks.\n4. Come back to LocalHub and tap Check connection.")
                .font(.footnote)
                .foregroundColor(.secondary)
            Link("Open LocalDevVPN in the App Store", destination: URL(string: "https://apps.apple.com/app/localdevvpn/id6755608044")!)
                .font(.footnote.weight(.semibold))
            Text("Only one VPN can be active at a time. If another VPN is on, turn it off first.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .card()
    }

    private var advancedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Advanced", systemImage: "gearshape.2.fill")
                .font(.headline)
            Text("Override tunnel peer IP")
                .font(.subheadline.weight(.semibold))
            TextField("Leave empty for automatic", text: $peerIP)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Text("Leave this empty to find the tunnel automatically. Try 10.7.0.1 if the connection fails.")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(spacing: 10) {
                Button("Save") {
                    model.setOverridePeerIP(peerIP)
                    model.notice = Notice(kind: .success, title: "Saved", message: "Tunnel peer IP override saved. Tap Reconnect to use it.")
                }
                .buttonStyle(.bordered)
                Button("Clear") {
                    peerIP = ""
                    model.setOverridePeerIP("")
                }
                .buttonStyle(.bordered)
            }
        }
        .card()
    }
}
