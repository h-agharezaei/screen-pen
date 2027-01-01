import AppKit
import ScreenCaptureKit

/// A round lens that shows one display live and enlarged. The point under the mouse stays under the mouse.
/// Moving it only moves layers; the picture comes from ScreenCaptureKit, which sends a frame when something changes.
final class Magnifier: NSObject, SCStreamOutput, SCStreamDelegate {
    private static let size: CGFloat = 300

    let lens = CALayer()
    private let picture = CALayer()
    private var stream: SCStream?
    private var isInside = false
    /// Changes with every start and stop, so an answer that arrives late is ignored.
    private var run = 0
    private(set) var isRunning = false
    /// Called when the capture fails, or with nil when the user stops it from the menu bar.
    var onStop: ((Error?) -> Void)?

    override init() {
        super.init()
        lens.bounds = CGRect(x: 0, y: 0, width: Self.size, height: Self.size)
        lens.cornerRadius = Self.size / 2
        lens.masksToBounds = true
        lens.borderWidth = 3
        lens.borderColor = CGColor(gray: 1, alpha: 0.9)
        lens.backgroundColor = CGColor(gray: 0, alpha: 1) // Beyond the edge of the screen.
        lens.isHidden = true
        picture.zPosition = -1
        lens.addSublayer(picture)
    }

    /// `window` holds the lens and is left out of the picture; otherwise the lens would show itself.
    func start(display: CGDirectDisplayID, scale: CGFloat, window: CGWindowID) {
        guard !isRunning else { return }
        isRunning = true
        run += 1
        let run = run
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, error in
            DispatchQueue.main.async {
                guard let self, self.run == run else { return }
                guard let source = content?.displays.first(where: { $0.displayID == display }),
                      let own = content?.windows.first(where: { $0.windowID == window }) else {
                    return self.fail(error ?? CocoaError(.featureUnsupported))
                }
                self.capture(source, without: own, scale: scale)
            }
        }
    }

    private func capture(_ display: SCDisplay, without window: SCWindow, scale: CGFloat) {
        let settings = SCStreamConfiguration()
        settings.width = Int(CGFloat(display.width) * scale)
        settings.height = Int(CGFloat(display.height) * scale)
        settings.minimumFrameInterval = CMTime(value: 1, timescale: 60) // 30 saves next to nothing.
        settings.showsCursor = false // The real one is above the lens.
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: [window]),
                              configuration: settings, delegate: self)
        do { try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main) } catch { return fail(error) }
        self.stream = stream
        stream.startCapture { [weak self] error in
            guard let error else { return }
            DispatchQueue.main.async { if self?.stream === stream { self?.fail(error) } }
        }
    }

    func stop() {
        guard isRunning else { return }
        run += 1
        isRunning = false
        stream?.stopCapture { _ in }
        stream = nil
        picture.contents = nil
        lens.isHidden = true
    }

    private func fail(_ error: Error?) {
        stop()
        onStop?(error)
    }

    /// Puts the lens at `point`, in the coordinates of a screen of `size`.
    func move(to point: CGPoint, on size: CGSize, zoom: CGFloat) {
        isInside = CGRect(origin: .zero, size: size).contains(point)
        lens.isHidden = !isInside || picture.contents == nil
        lens.position = point
        picture.bounds = CGRect(x: 0, y: 0, width: size.width * zoom, height: size.height * zoom)
        picture.anchorPoint = CGPoint(x: point.x / size.width, y: point.y / size.height)
        picture.position = CGPoint(x: Self.size / 2, y: Self.size / 2)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === self.stream, let pixels = buffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue() else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = surface
        lens.isHidden = !isInside
        CATransaction.commit()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            guard stream === self.stream else { return }
            self.fail((error as? SCStreamError)?.code == .userStopped ? nil : error)
        }
    }
}
