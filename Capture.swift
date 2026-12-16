import AppKit
import AVFoundation
import Combine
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

    func screenshot() { begin(record: false) }
    func start() { begin(record: true) }

    private func begin(record: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !testRun, !isBusy, !isRecording, quit == nil else { return }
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

    func stop() {
        dispatchPrecondition(condition: .onQueue(.main))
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
        isRecording = false
        isBusy = false
        recordingPending = false
        status = message
        statusChanged()
        if quit == nil { flash(message) }
        reply()
    }

    static func destination(movie: Bool) -> URL {
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let prefix = movie ? "Recording" : "Screenshot"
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
private final class DisplayMovie: NSObject, SCStreamDelegate, SCStreamOutput {
    private let queue = DispatchQueue(label: "SteamController.Movie", qos: .userInitiated)
    private let writer: AVAssetWriter
    private let track: AVAssetWriterInput
    private var first: CMTime?
    private var latest: CMTime = .zero
    private var startedAt: Double = 0
    private var ended = false
    private(set) var stream: SCStream!
    var interrupted: (() -> Void)?

    init(filter: SCContentFilter, config: SCStreamConfiguration, url: URL) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        track = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: config.width, AVVideoHeightKey: config.height
        ])
        super.init()
        track.expectsMediaDataInRealTime = true
        guard writer.canAdd(track) else { throw CocoaError(.fileWriteUnknown) }
        writer.add(track)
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
              let raw = info.first?[.status] as? Int, raw == SCFrameStatus.complete.rawValue,
              sample.presentationTimeStamp.isNumeric else { return }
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
