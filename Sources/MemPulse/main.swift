import AppKit
import MemPulseCore

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = MemPulseAppDelegate()
    app.delegate = delegate
    app.run()
}
