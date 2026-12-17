import SwiftUI

enum HubTab: String, CaseIterable, Identifiable {
    case home, apps, sources, certificates, device, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .apps: return "Apps"
        case .sources: return "Sources"
        case .certificates: return "Certificates"
        case .device: return "Device"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .apps: return "square.grid.2x2.fill"
        case .sources: return "tray.and.arrow.down.fill"
        case .certificates: return "checkmark.seal.fill"
        case .device: return "ipad.and.iphone"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: HubModel
    @State private var selection: HubTab? = .home
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Theme.accent)
        .preferredColorScheme(colorScheme)
        .overlay(alignment: .top) {
            if let busy = model.busyTitle {
                BusyOverlay(title: busy)
            }
        }
        .alert(
            model.notice?.title ?? "",
            isPresented: Binding(
                get: { model.notice != nil },
                set: { newValue in if !newValue { model.notice = nil } }
            )
        ) {
            Button("OK", role: .cancel) { model.notice = nil }
        } message: {
            Text(model.notice?.message ?? "")
        }
        .sheet(isPresented: twoFactorBinding) {
            TwoFactorSheet().environmentObject(model)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await model.refreshDeviceStatus() }
            } else if phase == .background {
                BackgroundRefreshManager.schedule()
            }
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private var twoFactorBinding: Binding<Bool> {
        Binding(
            get: { model.twoFactorPrompt != nil },
            set: { newValue in if !newValue { model.cancelSignIn() } }
        )
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section {
                ForEach(HubTab.allCases) { tab in
                    NavigationLink(value: tab) {
                        Label(tab.title, systemImage: tab.icon)
                    }
                }
            } header: {
                Text("LocalHub")
            }
            Section {
                HStack(spacing: 8) {
                    StatusDot(color: sidebarStatusColor)
                    Text(sidebarStatusText)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("LocalHub")
    }

    private var sidebarStatusColor: Color {
        if model.deviceStatus.reachable { return .green }
        if model.deviceStatus.vpnConnected { return .orange }
        return .red
    }

    private var sidebarStatusText: String {
        if model.deviceStatus.reachable { return "Device ready" }
        if model.isSignedIn { return "Device not ready" }
        return "Not signed in"
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .home {
        case .home:
            HomeView(selection: $selection)
        case .apps:
            AppsView()
        case .sources:
            SourcesView()
        case .certificates:
            CertificatesView()
        case .device:
            DeviceView()
        case .settings:
            SettingsView()
        }
    }
}

struct BusyOverlay: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .padding(.top, 8)
        .padding(.horizontal, 16)
    }
}
