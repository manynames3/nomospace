import SwiftUI
import QuickLookThumbnailing

struct FindingsList: View {
    @ObservedObject var model: AuditViewModel
    @Binding var showIssues: Bool
    @State private var focus: String?
    @State private var ascending = false

    var body: some View {
        let visible = model.filteredFindings
        let current = visible.first { $0.id == focus } ?? visible.first
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 14) {
                    HStack {
                        let total = model.findings.reduce(Int64.zero) { $0 + $1.sizeBytes }
                        Text(total.storageString).font(.system(size: 33, weight: .bold))
                        Text("to review").font(.title2.weight(.medium))
                        Spacer()
                        if !model.scanIssues.isEmpty {
                            Button("\(model.scanIssues.count) scan issues", systemImage: "exclamationmark.circle") { showIssues = true }
                                .buttonStyle(.link)
                        }
                    }
                    breakdown
                    HStack {
                        Picker("Filter", selection: $model.activeFilter) {
                            ForEach(FindingFilter.allCases) { filter in Text(filter.title).tag(filter) }
                        }.labelsHidden().frame(maxWidth: 160)
                        Spacer()
                        TextField("Search folders", text: $model.searchText)
                            .textFieldStyle(.roundedBorder).frame(maxWidth: 230)
                    }
                    HStack {
                        Text(model.didCancelScan ? "Previous scan" : "\(visible.count) results")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Select rebuildable", action: model.selectSafeFindings)
                            .buttonStyle(.link)
                            .disabled(!visible.contains { $0.risk.allowsDefaultSelection && !model.selectedIDs.contains($0.id) && model.unavailableReason($0) == nil })
                        Divider().frame(height: 14)
                        Button("Size", systemImage: ascending ? "arrow.up" : "arrow.down") { ascending.toggle() }
                            .buttonStyle(.plain)
                    }
                    if visible.isEmpty {
                        ContentUnavailableView {
                            Label("No matching folders", systemImage: "magnifyingglass")
                        } actions: {
                            Button("Clear filters") { model.activeFilter = .all; model.searchText = "" }
                        }
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(ascending ? Array(visible.reversed()) : visible) { item in
                                    row(item, active: item.id == current?.id)
                                    Divider()
                                }
                            }
                        }
                    }
                }.padding(.horizontal, 26).padding(.top, 22)
                Divider()
                Group {
                    if let current {
                        FolderDetails(model: model, item: current).id(current.id)
                    } else { Color.clear }
                }.frame(minWidth: 320, idealWidth: 390, maxWidth: 440, maxHeight: .infinity)
                    .background(AppTheme.page)
            }
            Divider()
            SelectionBar(model: model, visible: Set(visible.map(\.id)))
        }
    }

    private var breakdown: some View {
        let totals = Dictionary(grouping: model.findings, by: \.risk).mapValues {
            $0.reduce(Int64.zero) { $0 + $1.sizeBytes }
        }
        let risks = RiskLevel.allCases.filter { totals[$0, default: 0] > 0 }
        let total = max(1, totals.values.reduce(0, +))
        return VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(risks) { risk in
                        RoundedRectangle(cornerRadius: 3).fill(risk.tint)
                            .frame(width: (geo.size.width - CGFloat(risks.count - 1) * 2) * CGFloat(totals[risk, default: 0]) / CGFloat(total))
                    }
                }
            }.frame(height: 10)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), alignment: .leading)]) {
                ForEach(risks) { risk in
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(risk.tint).frame(width: 9, height: 9)
                        Text(risk.title).foregroundStyle(.secondary)
                        Text(totals[risk, default: 0].storageString).bold()
                    }.font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
        }.padding(.bottom, 6).help("Estimated sizes, including inspection-only folders. Available disk space may differ.")
    }

    private func row(_ item: StorageFinding, active: Bool) -> some View {
        let reason = model.unavailableReason(item)
        let selected = model.selectedIDs.contains(item.id)
        return HStack(spacing: 12) {
            Toggle(item.title, isOn: Binding(get: { selected }, set: { _ in model.toggle(item) }))
                .toggleStyle(.checkbox).labelsHidden().controlSize(.large)
                .disabled(reason != nil && !selected).help(reason ?? "Include in review")
            Button {
                focus = item.id
            } label: {
                HStack(spacing: 10) {
                    FindingIcon(item: item)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                        Text(item.source).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Text(reason == nil ? item.actionLabel : "Inspect only")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(reason == nil ? item.risk.tint : AppTheme.textMuted)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(item.risk.tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                        .fixedSize()
                    Text(item.sizeBytes.storageString).monospacedDigit().fontWeight(.semibold)
                        .frame(width: 79, alignment: .trailing)
                }.frame(minHeight: 65).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Inspect \(item.title)")
        }
        .padding(.horizontal, 12)
        .background(active ? AppTheme.accentSubtle : .clear, in: RoundedRectangle(cornerRadius: 8))
    }
}

extension StorageFinding {
    var isAerial: Bool { path.hasSuffix("/com.apple.wallpaper/aerials/videos") }
    var actionLabel: String { isAerial ? "Settings may reset" : risk.title }
}

struct FindingIcon: View {
    let item: StorageFinding
    var size: CGFloat = 36

    private var style: (String, Color) {
        if item.isAerial { return ("mountain.2.fill", .teal) }
        switch item.category {
        case .adobePhoto: return ("camera.fill", .indigo)
        case .developer:
            if item.title.hasPrefix("npm") { return ("shippingbox", .red) }
            if item.title.contains("Model") { return ("cube", .purple) }
            return ("hammer.fill", .blue)
        case .browser: return ("globe", .cyan)
        default: return (item.category.symbolName, .teal)
        }
    }

    var body: some View {
        Image(systemName: style.0)
            .font(.system(size: size * 0.52, weight: .medium))
            .foregroundStyle(.white).frame(width: size, height: size)
            .background(style.1.gradient, in: RoundedRectangle(cornerRadius: size * 0.23))
            .accessibilityHidden(true)
    }
}

private struct FolderDetails: View {
    @ObservedObject var model: AuditViewModel
    let item: StorageFinding
    @State private var inspecting = false
    @State private var details: FolderBreakdown?
    @State private var thumbnail: NSImage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().scaledToFit()
                        .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    FindingIcon(item: item, size: 68)
                }
                Text(item.title).font(.system(size: 22, weight: .bold))
                Text(item.explanation).foregroundStyle(.secondary)
                Divider()
                if let reason = model.unavailableReason(item) {
                    Label("Inspection only", systemImage: "lock").bold()
                    Text(reason)
                }
                Text("What changes if I remove it?").bold()
                Text(item.sideEffect).foregroundStyle(.secondary)
                Divider()
                Label("Folder location", systemImage: "folder").bold()
                Text(item.path).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                HStack {
                    Button("Show in Finder") { model.revealInFinder(item) }
                    Button(inspecting ? "Inspecting…" : "Inspect contents") {
                        inspecting = true
                        Task {
                            details = await FolderInspector.inspect(item.url)
                            inspecting = false
                        }
                    }.disabled(inspecting)
                }
                if let details {
                    Text("Largest items among \(details.inspectedChildren) of \(details.totalChildren) checked").bold()
                    ForEach(details.children) { child in
                        HStack {
                            Text(child.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(child.sizeBytes.storageString).monospacedDigit()
                        }.font(.callout)
                    }
                    if details.skippedCount > 0 {
                        Text("\(details.skippedCount) entries unavailable or partially measured.").foregroundStyle(.secondary)
                    }
                }
            }.font(.system(size: 14)).lineSpacing(2).frame(maxWidth: .infinity, alignment: .leading).padding(26)
        }
        .task(id: item.id) {
            guard item.isAerial, model.unavailableReason(item) == nil else { return }
            #if DEBUG
            if model.previewFixturesActive { return }
            #endif
            let folder = item.url
            let movie = await Task.detached(priority: .utility) {
                let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                return files?.first { file in
                    guard ["mov", "mp4"].contains(file.pathExtension.lowercased()),
                          let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
                    return values.isRegularFile == true && values.isSymbolicLink == false
                }
            }.value
            guard let movie, !Task.isCancelled else { return }
            if let image = await Self.moviePreview(movie), !Task.isCancelled {
                thumbnail = NSImage(cgImage: image, size: .zero)
            }
        }
    }

    // Older SDKs cannot pass QLThumbnailRepresentation across the main actor boundary.
    private nonisolated static func moviePreview(_ movie: URL) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: movie, size: CGSize(width: 380, height: 215), scale: 2, representationTypes: .thumbnail
        )
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }
}
