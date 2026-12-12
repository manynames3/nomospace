import SwiftUI

struct ContentView: View {
    @StateObject private var model: AuditViewModel
    @State private var section: AppSection = .audit
    @State private var showIssues = false
    @State private var confirmRescan = false
    @Environment(\.scenePhase) private var phase

    init(viewModel: AuditViewModel = AuditViewModel()) {
        _model = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            Group {
                switch section {
                case .history: HistoryScreen(viewModel: model)
                case .guide: TrustGuideScreen(viewModel: model)
                case .about: AboutScreen(viewModel: model)
                case .audit: audit
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AppTheme.panel)
        .tint(AppTheme.accent)
        .onChange(of: phase) { _, value in
            if value == .active { model.refreshCapacity() }
        }
        .sheet(isPresented: $showIssues) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Scan coverage").font(.title)
                Text("Some locations could not be measured completely. For permission errors, allow Full Disk Access in System Settings and scan again.")
                List(model.scanIssues) { issue in
                    VStack(alignment: .leading) {
                        Text(issue.path).textSelection(.enabled)
                        Text(issue.message).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Button("Open Full Disk Access", action: model.openFullDiskAccessSettings)
                    Spacer()
                    Button("Done") { showIssues = false }.keyboardShortcut(.cancelAction)
                }
            }.padding(24).frame(width: 580, height: 440)
        }
        .sheet(item: $model.lockedFeature) { feature in
            UnlockAccessView(viewModel: model, feature: feature)
        }
        .alert("Start a new scan?", isPresented: $confirmRescan) {
            Button("Cancel", role: .cancel) {}
            Button("Rescan", action: model.runAudit)
        } message: { Text("New results will replace your current selection.") }
        .alert(item: $model.reportExportResult) { result in
            Alert(title: Text(result.title), message: Text(result.message))
        }
    }

    @ViewBuilder private var audit: some View {
        if model.isMoving {
            ProgressView("Checking for open files and moving selected items to Trash…")
        } else if let result = model.cleanupResult {
            CleanupReceipt(model: model, result: result)
        } else if let draft = model.cleanupDraft {
            CleanupReview(model: model, draft: draft).id(draft.id)
        } else if model.isScanning {
            VStack(spacing: 18) {
                ProgressView()
                Text(model.scanProgress.phase).font(.title2.bold())
                Text("\(model.scanProgress.scannedItems) paths checked · \(model.scanProgress.foundItems) findings")
                Text(model.scanProgress.currentPath).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(.secondary).frame(maxWidth: 540)
                Button("Cancel scan", action: model.cancelAudit)
            }
        } else if model.findings.isEmpty {
            StartScreen(model: model, showIssues: $showIssues)
        } else {
            FindingsList(model: model, showIssues: $showIssues)
        }
    }

    private var header: some View {
        HStack(spacing: 18) {
            Button { section = .audit } label: {
                HStack(spacing: 6) {
                    NomospaceMark(size: 32)
                    (Text("Nomo").bold() + Text("Space")).font(.system(size: 18))
                }
            }.help("Return to scan")
            Text(model.isFullVersion ? "Full access" : "Free scan")
                .font(.callout.weight(.medium)).foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(AppTheme.accentSubtle, in: RoundedRectangle(cornerRadius: 6))
            Spacer()
            if section != .audit {
                Button("Back to scan", systemImage: "arrow.left") { section = .audit }
            } else if !model.findings.isEmpty && !model.isScanning && model.cleanupDraft == nil && model.cleanupResult == nil {
                Button("Rescan", systemImage: "arrow.clockwise") {
                    if model.selectedIDs.isEmpty { model.runAudit() } else { confirmRescan = true }
                }
            }
            Divider().frame(height: 19)
            Button("History", systemImage: "clock.arrow.circlepath") { section = .history }
            Button("Help", systemImage: "questionmark.circle") { section = .guide }
            Menu {
                Button("About NomoSpace") { section = .about }
                Button("Copy product link", action: model.copySharableLink)
                Button("Save PDF report", action: model.savePDFReport)
                    .disabled(model.findings.isEmpty || model.isScanning)
                if !model.isFullVersion { Button("Enter access code") { model.requestUnlock() } }
            } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("More actions")
        }
        .disabled(model.isMoving)
        .buttonStyle(.plain).font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 24).frame(height: 60).background(AppTheme.page)
    }
}

private enum AppSection { case audit, history, guide, about }

private struct StartScreen: View {
    @ObservedObject var model: AuditViewModel
    @Binding var showIssues: Bool

    var body: some View {
        VStack(spacing: 17) {
            NomospaceMark(size: 130)
            Text(model.didCancelScan ? "Scan canceled" : model.lastScanDate == nil
                 ? "What’s filling up your Mac?" : "No findings left to review")
                .font(.system(size: 34, weight: .bold))
            Text(model.lastScanDate == nil
                 ? "Find large, hidden folders and see what would change if you removed them."
                 : "Scan again to check for changes in the locations NomoSpace can access.")
                .font(.system(size: 16)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(width: 465)
            if let free = model.diskAvailableBytes, let total = model.diskTotalBytes, total > 0 {
                Divider()
                HStack(spacing: 14) {
                    Image(systemName: "internaldrive.fill").font(.largeTitle).foregroundStyle(.secondary)
                    VStack(spacing: 8) {
                        HStack {
                            Text("Storage").bold()
                            Spacer()
                            Text("\(free.storageString) available of \(total.storageString)")
                        }
                        ProgressView(value: max(0, 1 - Double(free) / Double(total)))
                            .tint(free < total / 10 ? .orange : AppTheme.accent)
                    }
                }
                Divider()
            }
            if !model.scanIssues.isEmpty {
                Button("Review \(model.scanIssues.count) scan issues") { showIssues = true }
            }
            Button("Scan this Mac", systemImage: "viewfinder", action: model.runAudit)
                .buttonStyle(BrandPrimaryButtonStyle()).keyboardShortcut(.defaultAction)
            Label("Local scan. Nothing moves without your approval.", systemImage: "checkmark.shield")
                .foregroundStyle(.secondary)
            if !model.isFullVersion {
                HStack {
                    Text("Cleanup requires a beta code.").foregroundStyle(.secondary)
                    Button("Enter code") { model.requestUnlock() }.buttonStyle(.link)
                }.padding(.top, 10)
            }
        }.frame(width: 470)
    }
}
