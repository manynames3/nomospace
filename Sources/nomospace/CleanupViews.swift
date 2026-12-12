import SwiftUI

struct SelectionBar: View {
    @ObservedObject var model: AuditViewModel
    let visible: Set<String>

    var body: some View {
        let hidden = model.selectedIDs.subtracting(visible).count
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.selectedIDs.isEmpty ? "Choose items to review" : "\(model.selectedBytes.storageString) selected")
                    .font(.system(size: 16, weight: .semibold))
                HStack {
                    if hidden > 0 {
                        Button("\(hidden) hidden by filters") {
                            model.searchText = ""
                            model.activeFilter = .all
                        }.buttonStyle(.link)
                    }
                    if let free = model.diskAvailableBytes {
                        Text("\(free.storageString) available on disk").foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if !model.selectedIDs.isEmpty {
                Button("Clear selection", action: model.clearSelection).buttonStyle(.link)
            }
            Button("Review selection", systemImage: "arrow.right", action: model.prepareCleanup)
                .buttonStyle(BrandPrimaryButtonStyle()).disabled(model.selectedIDs.isEmpty)
        }.padding(.horizontal, 28).padding(.vertical, 16)
    }
}

struct CleanupReview: View {
    @ObservedObject var model: AuditViewModel
    let draft: CleanupDraft
    @State private var acknowledged = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Button("Back to results", systemImage: "arrow.left") { model.cleanupDraft = nil }
                    .buttonStyle(.link)
                Text("Review \(draft.totalBytes.storageString)").font(.system(size: 30, weight: .bold))
                Text("Nothing moves until you confirm. Empty Trash later to free space.").foregroundStyle(.secondary)
                ScrollView {
                    ForEach(draft.findings) { item in
                        HStack(alignment: .top, spacing: 14) {
                            FindingIcon(item: item)
                            VStack(alignment: .leading, spacing: 7) {
                                Text(item.title).font(.headline)
                                Text(item.sideEffect).foregroundStyle(.secondary)
                                Text(item.path).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                                if let issue = model.unavailableReason(item) {
                                    Text(issue).foregroundStyle(AppTheme.amber)
                                }
                            }
                            Spacer()
                            Text(item.sizeBytes.storageString).bold()
                            Button {
                                model.toggle(item)
                                if model.selectedIDs.isEmpty { model.cleanupDraft = nil }
                                else { model.prepareCleanup() }
                            } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.plain).help("Remove \(item.title) from selection")
                        }.padding(.vertical, 12)
                        Divider()
                    }
                }
            }.padding(32)
            Divider()
            VStack(alignment: .leading, spacing: 18) {
                if model.isFullVersion {
                    Image(systemName: "trash").font(.system(size: 44)).foregroundStyle(AppTheme.accent)
                    Text("Move to Trash?").font(.title.bold())
                    Text("Check the contents of Trash before emptying it. You can restore items while they’re still there.")
                    if draft.hasReviewItems {
                        Toggle("I reviewed the selected paths and understand the risks to local files and app data.", isOn: $acknowledged)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Move to Trash (\(draft.findings.count))", action: model.moveDraftToTrash)
                        .buttonStyle(BrandPrimaryButtonStyle())
                        .disabled(draft.hasReviewItems && !acknowledged)
                    Button("Cancel") { model.cleanupDraft = nil }.keyboardShortcut(.cancelAction)
                } else {
                    NomospaceMark(size: 78)
                    Text("Unlock cleanup").font(.title.bold())
                    Text("Use a beta code to move selected items to Trash, keep a local history and save PDF reports.")
                    Button("Enter access code", systemImage: "key") { model.requestUnlock() }
                        .buttonStyle(BrandPrimaryButtonStyle())
                    Button("Request a beta code by email", action: model.openAccessCodeRequest).buttonStyle(.link)
                    Text("Your selection stays here. You’ll confirm the move separately.").foregroundStyle(.secondary)
                }
            }.font(.system(size: 15)).lineSpacing(2).padding(34)
                .frame(width: 390).frame(maxHeight: .infinity).background(AppTheme.page)
        }
    }
}

struct CleanupReceipt: View {
    @ObservedObject var model: AuditViewModel
    let result: CleanupResult
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: result.moved.isEmpty ? "exclamationmark.circle" : "trash.fill")
                .font(.system(size: 52)).foregroundStyle(AppTheme.accent)
            Text(result.moved.isEmpty ? "Nothing moved" : "\(result.reclaimedBytes.storageString) moved to Trash")
                .font(.largeTitle.bold())
            if let free = model.diskAvailableBytes {
                Text("\(free.storageString) available on disk").foregroundStyle(.secondary)
            }
            ScrollView {
                ForEach(result.moved) { item in
                    HStack {
                        Text(item.title)
                        Spacer()
                        Text(item.sizeBytes.storageString).bold()
                    }
                    Divider()
                }
                ForEach(result.failed.indices, id: \.self) { index in
                    let (item, reason) = result.failed[index]
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Skipped \(item.title)").bold().foregroundStyle(AppTheme.amber)
                        Text(reason)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                }
            }.frame(maxHeight: 200)
            if !result.moved.isEmpty {
                Text("Check Trash before emptying it to free space. To restore an item, select it in Trash and choose File → Put Back when available.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button("Open Trash", action: model.openTrash).buttonStyle(BrandPrimaryButtonStyle())
            }
            Button("Back to results", action: model.dismissCleanupResult).buttonStyle(.link)
        }.frame(width: 540).padding(20)
    }
}
