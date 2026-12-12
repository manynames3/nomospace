import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class AuditViewModel: ObservableObject {
    @Published var findings: [StorageFinding] = []
    @Published var selectedIDs: Set<StorageFinding.ID> = []
    @Published var searchText = ""
    @Published var activeFilter: FindingFilter = .all
    @Published var isScanning = false
    @Published var scanProgress = ScanProgress.idle
    @Published var scanIssues: [ScanIssue] = []
    @Published var cleanupDraft: CleanupDraft?
    @Published var cleanupResult: CleanupResult?
    @Published var reportExportResult: ReportExportResult?
    @Published var lockedFeature: LockedFeature?
    @Published private(set) var isFullVersion: Bool
    @Published private(set) var activatedAt: Date?
    @Published var lastScanDate: Date?
    @Published private(set) var diskAvailableBytes: Int64?
    @Published private(set) var diskTotalBytes: Int64?
    @Published var didCancelScan = false

    private let scanner: StorageScanner
    private let cancellation = ScanCancellation()
    private let licenseStore: LicenseStore
    let historyStore: HistoryStore

    init(
        scanner: StorageScanner = StorageScanner(),
        historyStore: HistoryStore = HistoryStore(),
        licenseStore: LicenseStore = LicenseStore()
    ) {
        self.scanner = scanner
        self.historyStore = historyStore
        self.licenseStore = licenseStore
        self.isFullVersion = licenseStore.isFullAccessEnabled
        self.activatedAt = licenseStore.activatedAt
        self.diskAvailableBytes = VolumeMetrics.availableBytes()
        self.diskTotalBytes = VolumeMetrics.totalBytes()
    }

    #if DEBUG
    private(set) var previewFixturesActive = false

    func loadPreviewFixtures() {
        previewFixturesActive = true
        isFullVersion = false
        diskTotalBytes = 512_000_000_000
        diskAvailableBytes = 28_000_000_000
        let sizes: [String: Int64] = [
            "apple-aerial-wallpaper-videos": 48_000_000_000,
            "adobe-camera-raw-cache": 9_000_000_000,
            "huggingface-model-cache": 6_800_000_000,
            "xcode-derived-data": 4_500_000_000,
            "lightroom-classic-cache": 2_700_000_000,
            "npm-download-cache": 1_400_000_000
        ]
        findings = scanner.rules.compactMap { rule in
            sizes[rule.id].map { rule.finding(homeURL: URL(fileURLWithPath: "/Users/demo"), sizeBytes: $0) }
        }.sorted { $0.sizeBytes > $1.sizeBytes }
        selectedIDs = Set(findings.prefix(2).map(\.id))
        lastScanDate = Date()
    }
    #endif

    var ruleCount: Int {
        scanner.rules.count
    }

    var filteredFindings: [StorageFinding] {
        findings.filter { finding in
            matchesSearch(finding) && matchesFilter(finding)
        }
    }

    @Published private(set) var isMoving = false

    func refreshCapacity() {
        #if DEBUG
        if previewFixturesActive { return }
        #endif
        diskAvailableBytes = VolumeMetrics.availableBytes()
        diskTotalBytes = VolumeMetrics.totalBytes()
    }

    func unavailableReason(_ finding: StorageFinding) -> String? {
        #if DEBUG
        if previewFixturesActive { return nil }
        #endif
        return CleanupSafety.refusalReason(for: finding)
    }

    var selectedFindings: [StorageFinding] {
        findings.filter { selectedIDs.contains($0.id) }
    }

    var selectedBytes: Int64 {
        selectedFindings.reduce(0) { $0 + $1.sizeBytes }
    }

    func runAudit() {
        guard !isScanning, !isMoving, cleanupDraft == nil else { return }

        isScanning = true
        didCancelScan = false
        scanProgress = ScanProgress(
            phase: "Starting audit",
            currentPath: "",
            scannedItems: 0,
            foundItems: 0
        )
        cancellation.reset()
        Task { [self] in
            let report = await scanner.scan(
                progressHandler: { [weak self] progress in
                    Task { @MainActor in
                        self?.scanProgress = progress
                    }
                },
                shouldCancel: { [cancellation] in
                    cancellation.isCancelled
                }
            )
            if cancellation.isCancelled {
                isScanning = false
                didCancelScan = true
                scanProgress.phase = "Canceled"
                return
            }
            searchText = ""
            activeFilter = .all
            selectedIDs.removeAll()
            findings = report.findings
            var issues = report.issues
            if scanner.rules.isEmpty {
                issues.insert(
                    ScanIssue(
                        path: "Bundled rule library",
                        message: "nomospace could not load its cleanup rules. Reinstall the app or use a packaged build."
                    ),
                    at: 0
                )
            }
            scanIssues = issues
            lastScanDate = Date()
            refreshCapacity()
            isScanning = false
        }
    }

    func cancelAudit() {
        cancellation.cancel()
        scanProgress.phase = "Canceling"
    }

    func openFullDiskAccessSettings() {
        PermissionGuide.openFullDiskAccessSettings()
    }

    func dismissIssues() {
        scanIssues.removeAll()
    }

    func dismissCleanupResult() {
        cleanupResult = nil
    }

    func clearHistory() {
        objectWillChange.send()
        historyStore.clear()
    }

    var hasRiskySelection: Bool {
        selectedFindings.contains { $0.risk == .review }
    }

    var totalHistoryBytes: Int64 {
        historyStore.records.reduce(0) { $0 + $1.reclaimedBytes }
    }

    var historyRecords: [CleanupHistoryRecord] {
        historyStore.records
    }

    var accessStatusTitle: String {
        isFullVersion ? "Full Access" : "Evaluation Mode"
    }

    var accessStatusDetail: String {
        if isFullVersion {
            return "Cleanup, PDF reports, and local history are unlocked on this Mac."
        }
        return "Audits and findings are free. Cleanup and PDF reports require an access code."
    }

    func toggle(_ finding: StorageFinding) {
        if selectedIDs.remove(finding.id) == nil, unavailableReason(finding) == nil {
            selectedIDs.insert(finding.id)
        }
    }

    func selectSafeFindings() {
        selectedIDs.formUnion(CleanupSafety.bulkSelection(from: filteredFindings))
    }

    func clearSelection() {
        selectedIDs.removeAll()
    }

    func prepareCleanup() {
        guard !isMoving, !isScanning, !selectedFindings.isEmpty else { return }
        cleanupDraft = CleanupDraft(findings: selectedFindings)
    }

    func moveDraftToTrash() {
        guard requireFullVersion(.cleanup) else { return }
        guard let draft = cleanupDraft, !isMoving, !isScanning else { return }
        isMoving = true
        cleanupDraft = nil

        Task {
            let result = await TrashMover.moveToTrash(draft.findings)
            isMoving = false
            cleanupResult = result
            diskAvailableBytes = VolumeMetrics.availableBytes()

            let movedIDs = Set(result.moved.map(\.id))
            historyStore.record(result: result, movedFindings: result.moved)
            findings.removeAll { movedIDs.contains($0.id) }
            selectedIDs.subtract(movedIDs)
        }
    }

    func copySharableLink() {
        let url = "https://nomospace.pages.dev"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        reportExportResult = ReportExportResult(
            title: "Sharable Link Copied",
            message: "Copied \(url)."
        )
    }

    func savePDFReport() {
        guard !findings.isEmpty else {
            reportExportResult = ReportExportResult(
                title: "No PDF to Save",
                message: "Run a storage audit before saving a PDF report."
            )
            return
        }

        guard requireFullVersion(.pdf) else { return }

        let panel = NSSavePanel()
        panel.title = "Save nomospace Audit PDF"
        panel.nameFieldStringValue = "nomospace-audit-report.pdf"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.pdf]

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try AuditReport.writePDF(
                findings: findings,
                issues: scanIssues,
                lastScanDate: lastScanDate,
                ruleCount: ruleCount,
                historyRecords: historyRecords,
                to: url
            )
            reportExportResult = ReportExportResult(
                title: "PDF Saved",
                message: "Saved \(url.lastPathComponent)."
            )
        } catch {
            reportExportResult = ReportExportResult(
                title: "Save Failed",
                message: error.localizedDescription
            )
        }
    }

    func openTrash() {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".Trash", isDirectory: true)
        NSWorkspace.shared.open(trashURL)
    }

    func revealInFinder(_ finding: StorageFinding) {
        NSWorkspace.shared.activateFileViewerSelecting([finding.url])
    }

    func requestUnlock(for feature: LockedFeature = .fullAccess) {
        lockedFeature = feature
    }

    func dismissUnlockPrompt() {
        lockedFeature = nil
    }

    @discardableResult
    func activateFullVersion(code: String) -> Bool {
        guard licenseStore.activate(code: code) else { return false }
        isFullVersion = true
        activatedAt = licenseStore.activatedAt
        lockedFeature = nil
        if cleanupDraft != nil { return true }
        reportExportResult = ReportExportResult(
            title: "Full Access Unlocked",
            message: "Cleanup, PDF reports, and cleanup history are now enabled on this Mac."
        )
        return true
    }

    func openAccessCodeRequest() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "aidenrhaacloud@gmail.com"
        components.queryItems = [
            URLQueryItem(name: "subject", value: "nomospace access code"),
            URLQueryItem(
                name: "body",
                value: "Hi, I would like a nomospace access code for the direct-download Mac app."
            )
        ]

        if let url = components.url {
            NSWorkspace.shared.open(url)
        }
    }

    private func matchesSearch(_ finding: StorageFinding) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }

        return finding.title.localizedCaseInsensitiveContains(query)
            || finding.path.localizedCaseInsensitiveContains(query)
            || finding.source.localizedCaseInsensitiveContains(query)
            || finding.explanation.localizedCaseInsensitiveContains(query)
    }

    private func matchesFilter(_ finding: StorageFinding) -> Bool {
        switch activeFilter {
        case .all:
            true
        case .safe:
            finding.risk == .safe
        case .review:
            finding.risk == .review || finding.risk == .protected
        case .large:
            finding.sizeBytes >= 5 * 1_024 * 1_024 * 1_024
        case .apple:
            finding.category == .appleSystem
        case .developer:
            finding.category == .developer
        case .browser:
            finding.category == .browser
        case .personal:
            finding.category == .personal || finding.category == .media
        }
    }

    private func requireFullVersion(_ feature: LockedFeature) -> Bool {
        guard isFullVersion else {
            lockedFeature = feature
            return false
        }
        return true
    }
}

private final class ScanCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func reset() {
        lock.lock()
        cancelled = false
        lock.unlock()
    }
}

private enum TrashMover {
    static func moveToTrash(_ findings: [StorageFinding]) async -> CleanupResult {
        await Task.detached(priority: .userInitiated) {
            let fileManager = FileManager.default
            var failed: [(StorageFinding, String)] = []
            var moved: [StorageFinding] = []
            var reclaimed: Int64 = 0

            for finding in findings {
                // Always revalidate at the deletion sink. A rule label or an earlier
                // preview cannot make a now-unsafe or symlinked path deletable.
                if let reason = CleanupSafety.refusalReason(for: finding, checkProcesses: true) {
                    failed.append((finding, reason))
                    continue
                }
                do {
                    var resultingURL: NSURL?
                    try fileManager.trashItem(
                        at: finding.url,
                        resultingItemURL: &resultingURL
                    )
                    moved.append(finding)
                    // This is content moved, not disk space freed: Trash still uses disk.
                    reclaimed += finding.sizeBytes
                } catch {
                    failed.append((finding, error.localizedDescription))
                }
            }

            return CleanupResult(
                moved: moved,
                failed: failed,
                reclaimedBytes: reclaimed
            )
        }.value
    }
}
