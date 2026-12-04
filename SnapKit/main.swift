import AppKit

if CommandLine.arguments.contains("--selftest") {
    exit(SelfTest.run())
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = AppDelegate()
    application.delegate = appDelegate
    application.run()
}
