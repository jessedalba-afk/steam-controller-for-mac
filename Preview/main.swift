import Cocoa
import AVFoundation
import CoreMediaIO

// Live USB preview only. No audio output, capture files or network.
final class Preview:NSObject, NSApplicationDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let pipeline = DispatchQueue(label:"iPad.video")
    let image = NSImageView()
    let label = NSTextField(labelWithString:"Connecting to the iPad display…")
    let context = CIContext()
    var last:Double = 0
    let window = NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:600),
        styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
    func applicationDidFinishLaunching(_ n:Notification) {
        window.title = "iPad • Live USB Preview"
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        let view = window.contentView!
        image.frame = view.bounds
        image.autoresizingMask = [.width,.height]
        image.imageScaling = .scaleProportionallyUpOrDown
        view.addSubview(image)
        label.frame = NSRect(x:14,y:10,width:770,height:48)
        label.autoresizingMask = [.width,.maxYMargin]
        label.textColor = .white
        label.maximumNumberOfLines = 2
        view.addSubview(label)
        window.center()
        window.makeKeyAndOrderFront(nil)
        var p = CMIOObjectPropertyAddress(mSelector:CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),mScope:CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),mElement:CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var yes:UInt32=1
        CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject),&p,0,nil,4,&yes)
        NotificationCenter.default.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:session,queue:.main) { [weak self] n in
            if let err = n.userInfo?[AVCaptureSessionErrorKey] as? NSError {print(err.domain,err.code,err.localizedFailureReason ?? "",err.localizedRecoverySuggestion ?? "");if let sub=err.userInfo[NSUnderlyingErrorKey] as? NSError {print(sub.domain,sub.code,sub.localizedDescription)}}
            self?.message((n.userInfo?[AVCaptureSessionErrorKey] as? NSError)?.localizedDescription ?? "Stream unavailable")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+1) {self.connect()}
    }
    func message(_ text:String) {
        print(text);fflush(stdout)
        DispatchQueue.main.async {self.label.stringValue = text}
    }
    func connect() {
        guard let source = AVCaptureDevice.devices().first(where:{$0.hasMediaType(.muxed) && $0.localizedName=="iPad"}) else {
            message("Connect the unlocked iPad by USB and tap Trust.")
            DispatchQueue.main.asyncAfter(deadline:.now()+2) {self.connect()}
            return
        }
        pipeline.async {
            do {
                let input = try AVCaptureDeviceInput(device:source)
                let output = AVCaptureVideoDataOutput()
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
                output.alwaysDiscardsLateVideoFrames = true
                output.setSampleBufferDelegate(self,queue:self.pipeline)
                guard self.session.canAddInput(input) else {self.message("iPad input unavailable");return}
                self.session.addInput(input)
                guard self.session.canAddOutput(output) else {self.message("iPad display unavailable");return}
                self.session.addOutput(output)
                self.message("Waiting for iPad video…")
                self.session.startRunning()
            } catch {self.message(error.localizedDescription)}
        }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sample:CMSampleBuffer,from connection:AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now-last > 1/24,let buffer = CMSampleBufferGetImageBuffer(sample) else {return}
        if last == 0 {message("");print("Video received",CVPixelBufferGetWidth(buffer),CVPixelBufferGetHeight(buffer));fflush(stdout)}
        last = now
        let src = CIImage(cvPixelBuffer:buffer)
        let factor = min(1,1280 / max(src.extent.width,src.extent.height))
        let preview = src.transformed(by:CGAffineTransform(scaleX:factor,y:factor))
        guard let frame=context.createCGImage(preview,from:preview.extent) else {return}
        DispatchQueue.main.async {self.image.image = NSImage(cgImage:frame,size:.zero)}
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
let app=NSApplication.shared
let delegate=Preview()
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
