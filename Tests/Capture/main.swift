// No display enumeration, permission dialogs, controller or real captures.
import AppKit
import AVFoundation

let tiny = MacCapture.dimensions(width: 1921, height: 1081, movie: true)
precondition(tiny == (1920,1080))
let retina = MacCapture.dimensions(width: 6016, height: 3384, movie: true)
precondition(retina == (3840,2160))
let portrait = MacCapture.dimensions(width: 2880, height: 5120, movie: true)
precondition(portrait == (2160,3840))
let native = MacCapture.dimensions(width: 6016, height: 3384, movie: false)
precondition(native == (6016,3384))
print("PASS   Native screenshot dimensions and even H.264 landscape/portrait limits")

let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
defer {try? FileManager.default.removeItem(at:folder)}
let png = folder.appendingPathComponent(MacCapture.destination(movie:false).lastPathComponent)
let mov = MacCapture.destination(movie:true)
precondition(png.pathExtension == "png" && mov.pathExtension == "mov")
precondition(mov != MacCapture.destination(movie:true))
let bitmap = CGContext(data:nil,width:3,height:2,bitsPerComponent:8,bytesPerRow:0,
                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
let image = bitmap.makeImage()!
try MacCapture.save(image,to:png)
let data = try Data(contentsOf:png)
precondition(data.starts(with:[137,80,78,71,13,10,26,10]))
do {
    try MacCapture.save(image,to:png)
    preconditionFailure("Unexpectedly overwrote a screenshot")
} catch {
    let unchanged = try Data(contentsOf:png)
    precondition(data == unchanged)
}
print("PASS   Lossless PNG, unique movie names and no overwrites")

precondition(TabletCapture.eligible(name:"iPad",muxed:true,connected:true))
precondition(!TabletCapture.eligible(name:"iPhone",muxed:true,connected:true))
precondition(!TabletCapture.eligible(name:"iPad",muxed:false,connected:true))
precondition(!TabletCapture.eligible(name:"iPad",muxed:true,connected:false))
precondition(MacCapture.destination(movie:true,iPad:true).lastPathComponent.hasPrefix("iPad Recording "))
precondition(MacCapture.destination(movie:false,iPad:true).lastPathComponent.hasPrefix("iPad Screenshot "))
print("PASS   USB display filter rejects phones, cameras and disconnected devices")

// Exercise the shared writer with generated black frames. Never touch a camera,
// display, audio device or the user's Movies folder.
do {
    let url = folder.appendingPathComponent(MacCapture.destination(movie:true,iPad:true).lastPathComponent)
    let queue = DispatchQueue(label:"test.synthetic.movie")
    let writer = try DisplayMovie(url:url,width:160,height:90,queue:queue)
    var buffer: CVPixelBuffer?
    precondition(CVPixelBufferCreate(nil,160,90,kCVPixelFormatType_32BGRA,nil,&buffer) == kCVReturnSuccess)
    let frame = buffer!
    CVPixelBufferLockBaseAddress(frame,[])
    memset(CVPixelBufferGetBaseAddress(frame)!,0,CVPixelBufferGetDataSize(frame))
    CVPixelBufferUnlockBaseAddress(frame,[])
    var format: CMVideoFormatDescription?
    precondition(CMVideoFormatDescriptionCreateForImageBuffer(allocator:nil,imageBuffer:frame,
                                                             formatDescriptionOut:&format) == noErr)
    for i in 0..<3 {
        var timing = CMSampleTimingInfo(duration:CMTime(value:1,timescale:30),
                                        presentationTimeStamp:CMTime(value:Int64(i),timescale:30),
                                        decodeTimeStamp:.invalid)
        var sample: CMSampleBuffer?
        precondition(CMSampleBufferCreateReadyWithImageBuffer(allocator:nil,imageBuffer:frame,
            formatDescription:format!,sampleTiming:&timing,sampleBufferOut:&sample) == noErr)
        queue.sync { writer.append(sample!) }
    }
    let done = DispatchSemaphore(value:0)
    writer.finalize { message in
        precondition(message.contains("saved"),message)
        done.signal()
    }
    precondition(done.wait(timeout:.now()+10) == .success)
    let asset = AVURLAsset(url:url)
    let tracks = asset.tracks(withMediaType:.video)
    precondition(tracks.count == 1 && tracks[0].naturalSize == CGSize(width:160,height:90))
    precondition(asset.tracks(withMediaType:.audio).isEmpty && asset.duration.seconds > 0)
    let reader = try AVAssetReader(asset:asset)
    let output = AVAssetReaderTrackOutput(track:tracks[0],outputSettings:[
        kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
    reader.add(output)
    precondition(reader.startReading() && output.copyNextSampleBuffer()?.imageBuffer != nil)
    reader.cancelReading()
    print("PASS   Synthetic USB frames encode to a playable silent MOV and decode at source dimensions")
}

if CommandLine.arguments.contains("--test") {
    let engine = MacCapture()
    engine.statusChanged={preconditionFailure("Capture tried to start during tests")}
    engine.flash={_ in preconditionFailure("Capture requested permission during tests")}
    engine.screenshot()
    engine.start()
    engine.screenshot(iPad:true)
    engine.start(iPad:true)
    engine.stop()
    precondition(!engine.isRecording && !engine.recordingPending && !engine.isBusy)
    print("PASS   Mac and iPad screen recording and screenshots disabled in test sessions")
}
