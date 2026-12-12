#if DEBUG
import AppKit
import SwiftUI

/// Generates sample-data previews by rendering the SAME SwiftUI views as the app.
/// No real user storage is scanned; every exported image is labeled SAMPLE DATA.
@MainActor
enum NativePreviewCapture {
    enum Failure: Error { case invalidArguments, emptyImage, invalidRepresentation }

    static func export(arguments: [String]) throws {
        guard let option = arguments.firstIndex(of: "--export-preview"),
              arguments.indices.contains(option + 1) else {
            throw Failure.invalidArguments
        }

        let destination = URL(fileURLWithPath: arguments[option + 1], isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        _ = NSApplication.shared

        let preview = AuditViewModel()
        preview.loadPreviewFixtures()
        try exportScreen(to: destination.appendingPathComponent("nomospace-audit.png"), viewModel: preview)
        preview.prepareCleanup()
        try exportScreen(to: destination.appendingPathComponent("nomospace-findings.png"), viewModel: preview)
    }

    private static func exportScreen(to url: URL, viewModel: AuditViewModel) throws {
        let width: CGFloat = 1152
        let height: CGFloat = 780
        let display = ContentView(viewModel: viewModel)
            .frame(width: width, height: height)
            .environment(\.colorScheme, .light)
            .overlay(alignment: .top) {
                Text("SAMPLE DATA  ·  UI PREVIEW")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(AppTheme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppTheme.mint, in: Capsule())
                    .padding(.top, 18)
                    .padding(.trailing, 14)
            }
        let host = NSHostingView(rootView: display)
        host.frame = CGRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .resizable, .closable],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        window.setContentSize(NSSize(width: width, height: height))
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        RunLoop.main.run(until: Date().addingTimeInterval(1.25))
        host.layoutSubtreeIfNeeded()

        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw Failure.emptyImage
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw Failure.invalidRepresentation
        }
        window.orderOut(nil)
        try png.write(to: url)
        print("Exported \(url.path), \(png.count) bytes")
    }
}
#endif
