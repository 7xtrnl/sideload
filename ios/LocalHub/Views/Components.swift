import SwiftUI
import UIKit

struct StatusDot: View {
    let color: Color
    var size: CGFloat = 10

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

struct Pill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundColor(color)
    }
}

struct ExpiryBadge: View {
    let date: Date?

    var body: some View {
        let info = describe()
        Text(info.0)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(info.1.opacity(0.15), in: Capsule())
            .foregroundColor(info.1)
    }

    private func describe() -> (String, Color) {
        guard let date else { return ("Expiry unknown", .gray) }
        if date <= Date() { return ("Expired", .red) }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if days <= 1 { return ("Expires today", .red) }
        if days <= 3 { return ("\(days) days left", .orange) }
        return ("\(days) days left", .green)
    }
}

struct RemoteIcon: View {
    let urlString: String?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        placeholder
                    case .empty:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Theme.gradient
            Image(systemName: "square.stack.3d.up.fill")
                .foregroundColor(.white)
                .font(.system(size: size * 0.42, weight: .semibold))
        }
    }
}

struct LocalIcon: View {
    let fileName: String?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let fileName, let image = UIImage(contentsOfFile: AppPaths.iconsDir.appendingPathComponent(fileName).path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.gradient
                    Image(systemName: "square.stack.3d.up.fill")
                        .foregroundColor(.white)
                        .font(.system(size: size * 0.42, weight: .semibold))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 46))
                .foregroundColor(Theme.accent.opacity(0.8))
            Text(title)
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.footnote)
                .foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.footnote.weight(.medium))
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

struct QuickAction: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(tint)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct InlineNoticeBanner: View {
    @EnvironmentObject var model: HubModel
    let notice: Notice

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .foregroundColor(iconColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title)
                    .font(.footnote.weight(.semibold))
                Text(notice.message)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                model.notice = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var iconName: String {
        switch notice.kind {
        case .error: return "exclamationmark.triangle.fill"
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var iconColor: Color {
        switch notice.kind {
        case .error: return .red
        case .success: return .green
        case .info: return .blue
        }
    }
}

/// Shared help text and buttons for the loopback VPN (LocalDevVPN or WireGuard).
/// Use `.card()` on it where needed.
struct WireGuardHelpContent: View {
    @EnvironmentObject var model: HubModel

    static let steps = "WireGuard steps:\n1. Install WireGuard from the App Store (free).\n2. Tap Save WireGuard config. The file is saved in Files under On My iPad > LocalHub.\n3. Open WireGuard, tap +, select Create from file or archive, and pick SideStore.conf.\n4. Allow the VPN configuration and turn the tunnel on.\n5. Come back to LocalHub and tap Check connection.\n6. Keep LocalHub open while it installs or refreshes apps."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Loopback VPN", systemImage: "lock.shield.fill")
                .font(.headline)
            Text("LocalHub reaches this device through a loopback VPN. LocalDevVPN is no longer on the App Store. If you still have it installed, turn it on. Otherwise use WireGuard with the SideStore config.")
                .font(.footnote)
                .foregroundColor(.secondary)
            Text(Self.steps)
                .font(.footnote)
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                Link("Get WireGuard", destination: URL(string: "https://apps.apple.com/app/wireguard/id1441195209")!)
                    .font(.footnote.weight(.semibold))
                Button("Save WireGuard config") { model.saveWireGuardConfig() }
                    .buttonStyle(.bordered)
            }
            Text("Only one VPN can be active at a time. If another VPN is on, turn it off first. On iPadOS 26.4 or newer, the pairing file must be a Remote Pairing file from the Local Sideloader.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

func shortUDID(_ udid: String) -> String {
    guard udid.count > 12 else { return udid }
    return "\(udid.prefix(8))…\(udid.suffix(4))"
}

func shortSerial(_ serial: String) -> String {
    guard serial.count > 12 else { return serial }
    return "\(serial.prefix(8))…\(serial.suffix(4))"
}
