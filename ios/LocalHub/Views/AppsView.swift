import SwiftUI
import UniformTypeIdentifiers

struct AppsView: View {
    @EnvironmentObject var model: HubModel
    @State private var showImporter = false
    @State private var selected: AppRecord?
    @State private var pendingRemoval: AppRecord?

    var body: some View {
        Group {
            if model.apps.isEmpty {
                EmptyStateView(
                    icon: "square.grid.2x2",
                    title: "No apps yet",
                    message: "Tap + to install an .ipa file, or add a source in Sources and install from there."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.apps) { record in
                            AppRow(
                                record: record,
                                onOpen: { selected = record },
                                onRefresh: { Task { await model.refreshApp(record) } },
                                onRemove: { pendingRemoval = record }
                            )
                        }
                    }
                    .padding(20)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Apps")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showImporter = true } label: {
                    Label("Install .ipa", systemImage: "plus")
                }
                .disabled(model.isBusy)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url):
                Task { await model.installImportedIPA(url: url) }
            case .failure(let error):
                model.presentError(error, title: "Could not open the file")
            }
        }
        .sheet(item: $selected) { record in
            AppDetailSheet(record: record).environmentObject(model)
        }
        .confirmationDialog(
            "Remove app?",
            isPresented: removalBinding,
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { record in
            Button("Remove \(record.name)", role: .destructive) {
                pendingRemoval = nil
                Task { await model.removeApp(record) }
            }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { record in
            Text("This removes \(record.name) from your device. The saved .ipa copy is deleted too.")
        }
    }

    private var removalBinding: Binding<Bool> {
        Binding(
            get: { pendingRemoval != nil },
            set: { newValue in if !newValue { pendingRemoval = nil } }
        )
    }
}

struct AppRow: View {
    let record: AppRecord
    let onOpen: () -> Void
    let onRefresh: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    LocalIcon(fileName: record.iconFile, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text("v\(record.version) (\(record.buildVersion))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            ExpiryBadge(date: record.expiresAt)
                            if record.isFromSource {
                                Pill(text: "Source", color: .purple)
                            } else {
                                Pill(text: "Imported", color: .blue)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button { onRefresh() } label: {
                    Label("Sign again and install", systemImage: "arrow.clockwise")
                }
                Button(role: .destructive) { onRemove() } label: {
                    Label("Remove", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .padding(6)
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

struct AppDetailSheet: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss
    let record: AppRecord
    @State private var confirmRemove = false

    private var current: AppRecord {
        model.apps.first(where: { $0.bundleIdentifier == record.bundleIdentifier }) ?? record
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let notice = model.notice {
                        InlineNoticeBanner(notice: notice)
                    }
                    HStack(spacing: 14) {
                        LocalIcon(fileName: current.iconFile, size: 72)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.name)
                                .font(.title3.weight(.bold))
                            Text("Version \(current.version) (\(current.buildVersion))")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                            Text(current.bundleIdentifier)
                                .font(.caption.monospaced())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        InfoRow(label: "Installed", value: HubModel.dateFormatter.string(from: current.installedAt))
                        InfoRow(label: "Last signed", value: HubModel.dateFormatter.string(from: current.refreshedAt))
                        InfoRow(label: "Expires", value: current.expiresAt.map { HubModel.dateFormatter.string(from: $0) } ?? "Unknown")
                        InfoRow(label: "Certificate", value: current.certificateSerial.map { shortSerial($0) } ?? "—")
                        InfoRow(label: "Team", value: current.teamName ?? "—")
                        InfoRow(label: "Source", value: current.sourceURL ?? "Imported .ipa")
                        if let size = current.storedIPASize {
                            InfoRow(label: "Saved .ipa", value: ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        }
                    }
                    .card()
                    VStack(spacing: 10) {
                        Button {
                            Task { await model.refreshApp(current) }
                        } label: {
                            Label("Sign again and install", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isBusy)
                        Button(role: .destructive) {
                            confirmRemove = true
                        } label: {
                            Label("Remove app", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(model.isBusy)
                    }
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(current.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .alert("Remove \(current.name)?", isPresented: $confirmRemove) {
                Button("Remove", role: .destructive) {
                    dismiss()
                    Task { await model.removeApp(current) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the app from your device and deletes the saved .ipa copy.")
            }
        }
    }
}
