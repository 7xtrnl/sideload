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
                InfoRow(label: "VPN tunnel", value: model.deviceStatus.vpnConnected ? "Connected" : "Not connected")
                InfoRow(label: "WireGuard server", value: DeviceService.shared.wireGuardServerRunning ? "Running" : "Off")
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
            Text("Connect the device to your PC with the Local Sideloader, open Step 1, and select Create pairing file. Send the file to this device, then import it here. LocalHub accepts lockdown pairing files and remote pairing files.")
                .font(.footnote)
                .foregroundColor(.secondary)
            PairingImportButton(title: model.hasPairingFile ? "Replace pairing file" : "Import pairing file")
        }
        .card()
    }

    private var vpnCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            WireGuardHelpContent()
            if let proxyError = DeviceService.shared.wireGuardServerError, !proxyError.isEmpty, !DeviceService.shared.wireGuardServerRunning {
                Text("WireGuard server did not start: \(proxyError). If SideStore is open, close it and tap Reconnect.")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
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
