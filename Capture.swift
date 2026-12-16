import AppKit
import AVFoundation
import Combine
import CoreMediaIO
import ScreenCaptureKit
import UniformTypeIdentifiers

// Main-queue UI owner. Only an explicit request may prompt for Screen Recording.
// A failed permission request never resumes recording later in the background.
final class MacCapture: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var isBusy = false
    @Published private(set) var recordingPending = false
    @Published private(set) var status = "Save to Movies / Steam Controller"
    var flash: (String) -> Void = { _ in }
    var statusChanged: () -> Void = {}
    private var movie: DisplayMovie?
    private var tablet: TabletCapture?
    private var quit: (() -> Void)?
    private var cancelled = false
    private let testRun = CommandLine.arguments.contains("--test")

    static var folder: URL {
        FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Steam Controller", isDirectory: true)
    }
    private static func createFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    func openFolder() {
        do {
            try Self.createFolder()
            if !NSWorkspace.shared.open(Self.folder) { flash("Cannot open the captures folder") }
        } catch { flash(error.localizedDescription) }
    }

    func screenshot(iPad: Bool = false) { begin(record: false, iPad: iPad) }
    func start(iPad: Bool = false) { begin(record: true, iPad: iPad) }

    private func begin(record: Bool, iPad: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !testRun, !isBusy, !isRecording, quit == nil else { return }
        if iPad { beginTablet(record: record); return }
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            finish("Allow Screen Recording in System Settings, then reopen the app")
            return
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        guard let id = (screen ?? NSScreen.main)?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            finish("No Mac display available")
            return
        }
        isBusy = true
        recordingPending = record
        cancelled = false
        status = record ? "Starting recording…" : "Saving screenshot…"
        statusChanged()
        Task { @MainActor [self] in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard !cancelled else { finish("Capture cancelled"); return }
                guard let display = content.displays.first(where: { $0.displayID == id }) else {
                    finish("The selected display disconnected")
                    return
                }
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let config = SCStreamConfiguration()
                let scale = Double(filter.pointPixelScale)
                let size = Self.dimensions(width: Double(display.width) * scale,
                                           height: Double(display.height) * scale, movie: record)
                config.width = size.width
                config.height = size.height
                config.showsCursor = record
                config.capturesAudio = false
                try Self.createFolder()
                let url = Self.destination(movie: record)
                if !record {
                    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    try await Task.detached(priority: .userInitiated) { try Self.save(image, to: url) }.value
                    finish("Screenshot saved in Movies / Steam Controller")
                    return
                }
                let session = try DisplayMovie(filter: filter, config: config, url: url)
                session.interrupted = { [weak self, weak session] in
                    guard let self, self.movie === session else { return }
                    self.stop()
                }
                movie = session
                try await session.stream.startCapture()
                recordingPending = false
                isBusy = false
                isRecording = true
                if cancelled { stop(); return }
                status = "Recording · press Start + Select to stop"
                statusChanged()
                flash(status)
            } catch {
                movie?.discard()
                finish(cancelled ? "Capture cancelled" : error.localizedDescription)
            }
        }
    }

    private func beginTablet(record: Bool) {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                // Never capture automatically when the user leaves the permission sheet.
                AVCaptureDevice.requestAccess(for: .video) { _ in }
            }
            finish("Allow Camera for the USB iPad display, then press Start + Select again")
            return
        }
        do { try Self.createFolder() } catch { finish(error.localizedDescription); return }
        let source = TabletCapture(url: Self.destination(movie: record, iPad: true), record: record)
        tablet = source
        isBusy = true
        cancelled = false
        recordingPending = record
        status = "Connecting to the USB iPad display…"
        statusChanged()
        source.started = { [weak self, weak source] in
            guard let self, self.tablet === source, !self.cancelled else { return }
            self.recordingPending = false
            self.isRecording = true
            self.isBusy = false
            self.status = "Recording iPad · press Start + Select to stop"
            self.statusChanged()
            self.flash(self.status)
        }
        source.finished = { [weak self, weak source] message in
            guard let self, let source, self.tablet === source else { return }
            self.finish(message)
        }
        source.start()
    }

    func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
        if let tablet {
            guard !cancelled else { return }
            cancelled = true
            isBusy = true
            status = isRecording ? "Saving iPad recording…" : "Cancelling iPad capture…"
            statusChanged()
            tablet.stop()
            return
        }
        if recordingPending {
            cancelled = true
            status = "Stopping recording…"
            statusChanged()
            return
        }
        guard isRecording, !isBusy, let session = movie else { return }
        isBusy = true
        status = "Saving recording…"
        statusChanged()
        session.stream.stopCapture { [self] _ in
            // macOS may already have stopped the stream from its status menu.
            // Always drain the writer, including in that case.
            session.finalize { [self] message in
                DispatchQueue.main.async { self.finish(message) }
            }
        }
    }

    func finishBeforeQuit(_ completion: @escaping () -> Void) {
        quit = completion
        if !isBusy && !isRecording {
            DispatchQueue.main.async { [weak self] in self?.reply() }
        } else { stop() }
    }
    private func reply() {
        let completion = quit
        quit = nil
        completion?()
    }
    private func finish(_ message: String) {
        movie = nil
        tablet = nil
        isRecording = false
        isBusy = false
        recordingPending = false
        status = message
        statusChanged()
        if quit == nil { flash(message) }
        reply()
    }

    static func destination(movie: Bool, iPad: Bool = false) -> URL {
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let prefix = (iPad ? "iPad " : "") + (movie ? "Recording" : "Screenshot")
        let name = "\(prefix) \(date.string(from: Date())) \(UUID().uuidString.prefix(8))"
        return folder.appendingPathComponent(name).appendingPathExtension(movie ? "mov" : "png")
    }

    static func dimensions(width: Double, height: Double, movie: Bool) -> (width: Int, height: Int) {
        guard movie else { return (Int(width.rounded()), Int(height.rounded())) }
        // Preserve aspect ratio on Retina and ultrawide displays. H.264
        // requires even dimensions and a bounded frame size.
        let scale = min(1, 3840 / max(width,height), 2160 / min(width,height))
        return (max(2, Int(width * scale) / 2 * 2), max(2, Int(height * scale) / 2 * 2))
    }
    static func save(_ image: CGImage, to url: URL) throws {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: url, options: .withoutOverwriting)
    }
}

// A single serial queue owns the movie writer from its first frame through
// finalization. There is no microphone or system audio input.
final class DisplayMovie: NSObject, SCStreamDelegate, SCStreamOutput {
    private let queue: DispatchQueue
    private let writer: AVAssetWriter
    private let track: AVAssetWriterInput
    private var first: CMTime?
    private var latest: CMTime = .zero
    private var startedAt: Double = 0
    private var ended = false
    private(set) var stream: SCStream!
    var interrupted: (() -> Void)?

    init(url: URL, width: Int, height: Int, queue: DispatchQueue) throws {
        self.queue = queue
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        track = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        super.init()
        track.expectsMediaDataInRealTime = true
        guard writer.canAdd(track) else { throw CocoaError(.fileWriteUnknown) }
        writer.add(track)
    }

    convenience init(filter: SCContentFilter, config: SCStreamConfiguration, url: URL) throws {
        try self.init(url: url, width: config.width, height: config.height,
                      queue: DispatchQueue(label: "SteamController.Movie", qos: .userInitiated))
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.queueDepth = 4
        stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
    }

    private func interrupt() {
        DispatchQueue.main.async { [weak self] in self?.interrupted?() }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { interrupt() }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard !ended, type == .screen, sample.isValid, sample.imageBuffer != nil,
              let info = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = info.first?[.status] as? Int, raw == SCFrameStatus.complete.rawValue else { return }
        append(sample)
    }

    func append(_ sample: CMSampleBuffer) {
        guard !ended, sample.presentationTimeStamp.isNumeric else { return }
        let time = sample.presentationTimeStamp
        if first == nil {
            guard writer.startWriting() else { ended = true; interrupt(); return }
            writer.startSession(atSourceTime: time)
            first = time
            startedAt = ProcessInfo.processInfo.systemUptime
        }
        guard writer.status == .writing else { ended = true; interrupt(); return }
        guard track.isReadyForMoreMediaData else { return }
        guard track.append(sample) else { ended = true; interrupt(); return }
        latest = time
    }

    func discard() {
        queue.async {
            self.ended = true
            self.stream = nil
            if self.writer.status == .writing { self.writer.cancelWriting() }
        }
    }

    func finalize(_ completion: @escaping (String) -> Void) {
        queue.async { [self] in
            ended = true
            stream = nil
            guard let first, writer.status == .writing else {
                completion(writer.error?.localizedDescription ?? "No video frames received")
                return
            }
            // Static desktops can go for seconds without emitting a frame.
            let elapsed = ProcessInfo.processInfo.systemUptime - startedAt
            let end = max(first + CMTime(seconds: elapsed, preferredTimescale: 600),
                          latest + CMTime(value: 1, timescale: 30))
            writer.endSession(atSourceTime: end)
            track.markAsFinished()
            writer.finishWriting { [writer] in
                completion(writer.status == .completed ? "Recording saved in Movies / Steam Controller"
                           : writer.error?.localizedDescription ?? "Recording could not be saved")
            }
        }
    }
}

// CoreMediaIO exposes a tethered iPad display as a muxed device. Never pick a
// camera by position, use a default video device or fall back to a Mac display.
final class TabletCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static func eligible(name: String, muxed: Bool, connected: Bool) -> Bool {
        name == "iPad" && muxed && connected
    }

    private let queue = DispatchQueue(label: "SteamController.USBDisplay", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let url: URL
    private let record: Bool
    private var ended = false
    private var observers = [NSObjectProtocol]()
    private var movie: DisplayMovie?
    var started: () -> Void = {}
    var finished: (String) -> Void = { _ in }

    init(url: URL, record: Bool) {
        self.url = url
        self.record = record
        super.init()
    }

    func start() {
        queue.async { [self] in
            var address = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
            var allow: UInt32 = 1
            guard CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address,
                                            0, nil, 4, &allow) == noErr else {
                end("USB display capture is unavailable")
                return
            }
            queue.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.connect() }
        }
    }

    private func connect() {
        guard !ended else { return }
        let sources = AVCaptureDevice.devices().filter {
            Self.eligible(name: $0.localizedName, muxed: $0.hasMediaType(.muxed), connected: $0.isConnected)
        }
        guard sources.count == 1, let source = sources.first else {
            end("Connect one unlocked iPad by USB and tap Trust")
            return
        }
        guard !source.isInUseByAnotherApplication else {
            end("Close QuickTime or another iPad preview, then try again")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: source)
            guard session.canAddInput(input) else { end("USB iPad input unavailable"); return }
            session.addInput(input)
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else { end("USB iPad display unavailable"); return }
            session.addOutput(output)
            for (event, object) in [(AVCaptureSession.runtimeErrorNotification, session as NSObject),
                                    (AVCaptureSession.wasInterruptedNotification, session),
                                    (AVCaptureDevice.wasDisconnectedNotification, source)] {
                observers.append(NotificationCenter.default.addObserver(forName: event, object: object, queue: nil) {
                    [weak self] _ in
                    self?.queue.async { [weak self] in self?.end("iPad screen disconnected") }
                })
            }
            session.startRunning()
            queue.asyncAfter(deadline: .now() + 5) { [weak self] in
                guard let self, self.movie == nil else { return }
                self.end("No video received · unlock the iPad and check USB")
            }
        } catch { end(error.localizedDescription) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !ended, sample.isValid, let buffer = sample.imageBuffer, sample.presentationTimeStamp.isNumeric else { return }
        do {
            if !record {
                let image = CIImage(cvPixelBuffer: buffer)
                guard let frame = CIContext().createCGImage(image, from: image.extent) else { return }
                try MacCapture.save(frame, to: url)
                end("iPad screenshot saved in Movies / Steam Controller")
                return
            }
            if movie == nil {
                let size = MacCapture.dimensions(width: Double(CVPixelBufferGetWidth(buffer)),
                                                 height: Double(CVPixelBufferGetHeight(buffer)), movie: true)
                let writer = try DisplayMovie(url: url, width: size.width, height: size.height, queue: queue)
                writer.interrupted = { [weak self] in self?.stop() }
                movie = writer
                DispatchQueue.main.async { [weak self] in self?.started() }
            }
            movie?.append(sample)
        } catch { end(error.localizedDescription) }
    }

    func stop() {
        queue.async { [self] in end("iPad capture cancelled") }
    }

    private func end(_ message: String) {
        guard !ended else { return }
        ended = true
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        output.setSampleBufferDelegate(nil, queue: nil)
        if session.isRunning { session.stopRunning() }
        let complete = { [self] (status: String) in
            DispatchQueue.main.async { self.finished(status) }
        }
        if let movie { movie.finalize(complete) }
        else { complete(message) }
    }
}
