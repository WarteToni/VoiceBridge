import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    if let idx = CommandLine.arguments.firstIndex(of: "--render-screenshots"),
       idx + 1 < CommandLine.arguments.count {
        app.setActivationPolicy(.prohibited)
        let outDir = CommandLine.arguments[idx + 1]
        do {
            try ScreenshotRenderer.renderAll(to: outDir)
            print("Rendered screenshots to \(outDir)")
            exit(0)
        } catch {
            fputs("Screenshot render failed: \(error)\n", stderr)
            exit(1)
        }
    }

    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
