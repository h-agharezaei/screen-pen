import AppKit

let app = NSApplication.shared
// Two copies, such as one in Applications and a fresh build, would fight over the shortcuts.
if let id = Bundle.main.bundleIdentifier,
   let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "ScreenPen is already running"
    alert.informativeText = "Quit it from the menu bar first to use this copy.\n\n" + (other.bundleURL?.path ?? "")
    alert.runModal()
    exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // No Dock icon; needed to appear over full-screen apps.
app.run()
