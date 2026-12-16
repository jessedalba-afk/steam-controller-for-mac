// No display enumeration, permission dialogs, controller or real captures.
import AppKit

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

if CommandLine.arguments.contains("--test") {
    let engine = MacCapture()
    engine.statusChanged={preconditionFailure("Capture tried to start during tests")}
    engine.flash={_ in preconditionFailure("Capture requested permission during tests")}
    engine.screenshot()
    engine.start()
    engine.stop()
    precondition(!engine.isRecording && !engine.recordingPending && !engine.isBusy)
    print("PASS   Screen recording and screenshots disabled in test sessions")
}
