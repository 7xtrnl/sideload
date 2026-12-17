import SwiftUI

struct SourcesView: View {
    @EnvironmentObject var model: HubModel
    @State private var showAddSource = false
    @State private var selectedSource: AppSource?
    @State private var pendingRemoval: AppSource?

    var body: some View {
        Group {
            if model.sources.isEmpty {
                EmptyStateView(
                    icon: "tray.and.arrow.down",
                    title: "No sources yet",
                    message: "Add an app source (AltStore / SideStore JSON format) to browse and install apps. Tap + to add one."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.sources) { source in
                            SourceCard(
                                source: source,
                                appCount: model.sourceDocuments[source.urlString]?.apps.count,
                                onOpen: { selectedSource = source },
                                onReload: { Task { await model.refreshSource(source) } },
                                onRemove: { pendingRemoval = source }
                            )
                        }
                    }
                    .padding(20)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Sources")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAddSource = true } label: {
                    Label("Add source", systemImage: "plus")
                }
                .disabled(model.isBusy)
            }
        }
        .sheet(isPresented: $showAddSource) {
            AddSourceSheet().environmentObject(model)
        }
        .sheet(item: $selectedSource) { source in
            SourceDetailSheet(source: source).environmentObject(model)
        }
        .confirmationDialog(
            "Remove source?",
            isPresented: removalBinding,
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { source in
            Button("Remove \(source.displayName)", role: .destructive) {
                pendingRemoval = nil
                model.removeSource(source)
            }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { _ in
            Text("Installed apps stay on your device. Only the source link is removed.")
        }
    }

    private var removalBinding: Binding<Bool> {
        Binding(
            get: { pendingRemoval != nil },
            set: { newValue in if !newValue { pendingRemoval = nil } }
        )
    }
}

struct SourceCard: View {
    let source: AppSource
    let appCount: Int?
    let onOpen: () -> Void
    let onReload: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    RemoteIcon(urlString: source.iconURL, size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(source.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text(source.urlString)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        if let appCount {
                            Text("\(appCount) app\(appCount == 1 ? "" : "s")")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button { onOpen() } label: {
                    Label("Open", systemImage: "folder")
                }
                Button { onReload() } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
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

struct SourceDetailSheet: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss
    let source: AppSource
    @State private var loadError: String?

    private var document: SourceDocument? {
        model.sourceDocuments[source.urlString]
    }

    var body: some View {
        NavigationStack {
            Group {
                if let document {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if let notice = model.notice {
                                InlineNoticeBanner(notice: notice)
                            }
                            if let busy = model.busyTitle {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text(busy).font(.footnote.weight(.medium))
                                }
                                .card()
                            }
                            if let subtitle = document.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                            if document.apps.isEmpty {
                                Text("This source has no apps.")
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                            ForEach(document.apps) { app in
                                SourceAppRow(app: app, source: source)
                            }
                        }
                        .padding(20)
                    }
                } else if let loadError {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 36))
                            .foregroundColor(.orange)
                        Text(loadError)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Try again") {
                            Task { await load() }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading \(source.displayName)…")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(source.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await model.refreshSource(source) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(model.isBusy)
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        loadError = nil
        let ok = await model.ensureSourceLoaded(source)
        if !ok {
            loadError = "Could not load this source. Check your internet connection and the URL."
        }
    }
}

struct SourceAppRow: View {
    @EnvironmentObject var model: HubModel
    let app: SourceApp
    let source: AppSource

    private var installed: AppRecord? {
        model.apps.first(where: { $0.bundleIdentifier == app.bundleIdentifier })
    }

    private var buttonTitle: String {
        if let installed {
            if let latest = app.latestVersion, installed.version != latest.version {
                return "Update"
            }
            return "Reinstall"
        }
        return "Install"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                RemoteIcon(urlString: app.iconURL, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if let dev = app.developerName, !dev.isEmpty {
                        Text(dev)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        if let latest = app.latestVersion {
                            Pill(text: "v\(latest.version)", color: Theme.accent)
                            if let size = latest.size {
                                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                        if app.beta == true {
                            Pill(text: "Beta", color: .orange)
                        }
                        if installed != nil {
                            Pill(text: "Installed", color: .green)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if !app.summary.isEmpty {
                Text(app.summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(4)
            }
            Button(buttonTitle) {
                Task { await model.installFromSource(app, source: source) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isBusy || app.latestVersion == nil)
        }
        .card()
    }
}

struct AddSourceSheet: View {
    @EnvironmentObject var model: HubModel
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://example.com/source.json", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Source URL")
                } footer: {
                    Text("Enter the URL of an AltStore / SideStore source JSON file. LocalHub reads the app list from that URL.")
                }
                if let errorText {
                    Section {
                        Text(errorText)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }
                Section {
                    Button("Add source") { submit() }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .font(.headline)
                }
            }
            .navigationTitle("Add source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorText = "Enter a source URL."
            return
        }
        errorText = nil
        dismiss()
        Task { await model.addSource(urlString: trimmed) }
    }
}
