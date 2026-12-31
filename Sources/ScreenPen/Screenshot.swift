import AppKit

enum Screenshot {
    /// Saves the screen under the mouse to the Desktop and copies it to the clipboard.
    static func take(hiding toolbar: NSWindow, completion: @escaping (Error?) -> Void) {
        guard CGPreflightScreenCaptureAccess() else {
            // macOS shows its own prompt with a link to System Settings.
            CGRequestScreenCaptureAccess()
            return completion(nil)
        }
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        guard let main = screens.first else { return completion(CocoaError(.featureUnsupported)) }
        // Coordinates, because the display numbers of screencapture need not follow the order of NSScreen.
        // screencapture measures from the top left of the main display, AppKit from its bottom left.
        let area = (screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main).frame
        let rect = [area.minX, main.frame.maxY - area.maxY, area.width, area.height]
            .map { String(Int($0)) }.joined(separator: ",")
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let file = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ScreenPen \(format.string(from: Date())).png")

        toolbar.orderOut(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-x", "-R\(rect)", file.path]
            process.terminationHandler = { _ in
                DispatchQueue.main.async {
                    toolbar.orderFrontRegardless()
                    guard let image = NSImage(contentsOf: file) else {
                        return completion(CocoaError(.fileWriteUnknown))
                    }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([image])
                    NSSound(named: "Pop")?.play()
                    completion(nil)
                }
            }
            do { try process.run() } catch {
                toolbar.orderFrontRegardless()
                completion(error)
            }
        }
    }
}
