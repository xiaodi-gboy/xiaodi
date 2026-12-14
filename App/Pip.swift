import AVKit
import SwiftUI
import ReplayKit

struct BroadcastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x:0,y:0,width:44,height:44))
        picker.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".Broadcast"
        picker.showsMicrophoneButton = false
        return picker
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
final class Canvas: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var video: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}
struct Preview: UIViewRepresentable {
    let pip: Pip
    func makeUIView(context: Context) -> Canvas { pip.canvas }
    func updateUIView(_ uiView: Canvas, context: Context) {}
}
private let renderStripItem: RCPaint = { x, y, w, h, size, rgb, label in
    let rect = CGRect(x:CGFloat(x), y:CGFloat(y), width:CGFloat(w), height:CGFloat(h))
    let color = UIColor(red:CGFloat((rgb >> 16) & 255) / 255,
                        green:CGFloat((rgb >> 8) & 255) / 255,
                        blue:CGFloat(rgb & 255) / 255,alpha:1)
    guard let label = label else {
        color.setFill()
        UIBezierPath(roundedRect:rect,cornerRadius:CGFloat(size)).fill()
        return
    }
    let text = String(cString:label) as NSString
    var font = UIFont.monospacedDigitSystemFont(ofSize:CGFloat(size),weight:.bold)
    let natural = text.size(withAttributes:[.font:font])
    let scale = min(1,rect.width / max(1,natural.width),rect.height / max(1,natural.height))
    font = font.withSize(font.pointSize * scale)
    let metrics = text.size(withAttributes:[.font:font])
    text.draw(at:CGPoint(x:rect.midX-metrics.width/2,y:rect.midY-metrics.height/2),
              withAttributes:[.font:font,.foregroundColor:color])
}

final class Pip: NSObject, ObservableObject, AVPictureInPictureSampleBufferPlaybackDelegate,
                 AVPictureInPictureControllerDelegate {
    let canvas = Canvas()
    private var controller: AVPictureInPictureController?
    @Published var warning = ""
    override init() {
        super.init()
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            warning = "设备不支持画中画"; return
        }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: canvas.video,
                                                                 playbackDelegate:self)
        controller = AVPictureInPictureController(contentSource: source)
        controller?.delegate = self
        controller?.requiresLinearPlayback = true
    }
    func toggle() {
        guard let c = controller else { return }
        if c.isPictureInPictureActive { c.stopPictureInPicture(); return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback,mode:.moviePlayback,options:[.mixWithOthers])
            try audio.setActive(true)
            guard c.isPictureInPicturePossible else { warning = "画中画尚未就绪"; return }
            warning = ""
            c.startPictureInPicture()
        } catch { warning = error.localizedDescription }
    }
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                     failedToStartPictureInPictureWithError error: Error) {
        warning = error.localizedDescription
    }
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    setPlaying playing: Bool) {}
    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start:.zero,duration:.positiveInfinity)
    }
    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool { false }
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
    static let stripAspect = CGFloat(RC_STRIP_WIDTH) / CGFloat(RC_STRIP_HEIGHT)
    private var wasWide: Bool?

    private func drawStrip(_ advice: Advice?, first: Int, log: [String], idle: Bool,
                           status: String, ai: Bool, compact: Bool) {
        let deck: [Int32] = Array(repeating:4,count:11) + [3,1]
        guard let a = advice, a.counts.count == 3, a.pool.count == 13 else {
            deck.withUnsafeBufferPointer { p in
                rc_strip(renderStripItem,idle ? p.baseAddress : nil,nil,0,-1,"","",status)
            }
            return
        }
        let picks = ai && a.winner < 0 && a.turn == 0
            ? a.options.prefix(compact ? 1 : 3).map { $0.move.isEmpty ? "-" : $0.move }.joined(separator:" ")
            : ""
        let pool = a.pool.map { Int32($0) }
        let counts = a.counts.map { Int32($0) }
        rc_strip(renderStripItem,pool,counts,Int32(first),a.winner < 0 ? Int32(a.turn) : -1,
                 log.joined(separator:" "),picks,a.winner >= 0 ? a.title : "")
    }

    func draw(_ advice: Advice?,round: Int,status: String,ai: Bool,compact: Bool,
              wide: Bool,first: Int,log: [String],idle: Bool) {
        let layer = canvas.video
        if wasWide != wide {
            layer.flushAndRemoveImage()
            wasWide = wide
        }
        let width = wide ? Int(RC_STRIP_WIDTH) : 780
        let height = wide ? Int(RC_STRIP_HEIGHT) : 340
        if layer.status == .failed { layer.flush() }
        guard layer.isReadyForMoreMediaData else { return }
        var buffer: CVPixelBuffer?
        let attr = [kCVPixelBufferIOSurfacePropertiesKey as String: [String:String]()] as CFDictionary
        guard CVPixelBufferCreate(nil,width,height,kCVPixelFormatType_32BGRA,attr,&buffer) == 0,
              let pixel = buffer else { return }
        CVPixelBufferLockBaseAddress(pixel,[])
        if let ctx = CGContext(data:CVPixelBufferGetBaseAddress(pixel),width:width,height:height,bitsPerComponent:8,
                               bytesPerRow:CVPixelBufferGetBytesPerRow(pixel),space:CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) {
            ctx.translateBy(x:0,y:CGFloat(height)); ctx.scaleBy(x:1,y:-1)
            UIGraphicsPushContext(ctx)
            if wide {
                drawStrip(advice,first:first,log:log,idle:idle,status:status,ai:ai,compact:compact)
            } else {
                UIColor(red:0.04,green:0.09,blue:0.11,alpha:1).setFill()
                ctx.fill(CGRect(x:0,y:0,width:780,height:340))
                func line(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:UIColor){
                    let attrs: [NSAttributedString.Key:Any] = [.font:UIFont.monospacedDigitSystemFont(ofSize:size,weight:.bold),
                                                                .foregroundColor:color]
                    let text = s as NSString
                    text.draw(at:CGPoint(x:x-text.size(withAttributes:attrs).width/2,y:y),withAttributes:attrs)
                }
                line("第 \(round) / 18 局",390,14,30,.lightGray)
                let title = advice.map { ai || $0.winner >= 0 ? $0.title : "轮到" + seats[$0.turn] } ?? status
                func fit(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ width: CGFloat, _ tint: UIColor) {
                    let font = UIFont.monospacedDigitSystemFont(ofSize:size,weight:.bold)
                    let length = (s as NSString).size(withAttributes:[.font:font]).width
                    line(s,x,y,size * min(1,width / max(1,length)),tint)
                }
                fit(title,390,60,65,742,.systemMint)
                if let a = advice {
                    for i in [1,2] {
                        line("\(seats[i]) \(a.counts[i])",i==1 ? 660:120,12,34,a.counts[i]<=2 ? .systemOrange:.white)
                    }
                    if ai && !compact && a.options.count > 1 {
                        let extra = Array(a.options.dropFirst().prefix(2))
                        for (idx,o) in extra.enumerated() {
                            let x: CGFloat = extra.count == 1 ? 390 : (idx == 0 ? 196 : 584)
                            fit("备选" + String(idx+1) + "  " + o.move.display,x,148,31,extra.count == 1 ? 740 : 365,.white)
                        }
                    } else {
                        line(ai ? a.reason : "仅记牌",390,148,30,.lightGray)
                    }
                    for i in 0..<13 {
                        let x = CGFloat(12-i)*58+42
                        line(ranks[i],x,210,35,.lightGray)
                        line(String(a.pool[i]),x,263,44,a.pool[i]==0 ? .darkGray:.white)
                    }
                }
            }
            UIGraphicsPopContext()
        }
        CVPixelBufferUnlockBaseAddress(pixel,[])
        var format: CMVideoFormatDescription?
        var sample: CMSampleBuffer?
        var time = CMSampleTimingInfo(duration:CMTime(value:35,timescale:100),
            presentationTimeStamp:CMClockGetTime(CMClockGetHostTimeClock()),decodeTimeStamp:.invalid)
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator:nil,imageBuffer:pixel,formatDescriptionOut:&format)==0,
              let fmt = format,
              CMSampleBufferCreateReadyWithImageBuffer(allocator:nil,imageBuffer:pixel,formatDescription:fmt,
                                                       sampleTiming:&time,sampleBufferOut:&sample)==0,
              let frame = sample else { return }
        layer.enqueue(frame)
    }
}
