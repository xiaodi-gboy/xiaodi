import ReplayKit
import Vision
import ImageIO
import CoreImage

final class SampleHandler: RPBroadcastSampleHandler {
    private var last = -Double.infinity
    private var areas = Feed.defaults
    private var history = [Frame]()
    private var previous: [String] = []
    private var revision = Date.distantPast
    private lazy var renderer = CIContext(options: [.cacheIntermediates: false])
    private var templateEnabled = false

    private func matchTable(_ image: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) {
        let source = CIImage(cvPixelBuffer: image).oriented(orientation)
        let box = source.extent
        guard abs(box.width / box.height - 1280.0 / 591.0) < 0.04 else {
            previous = []
            publish(Frame(cards: [], counts: [], status: "牌桌比例不匹配"))
            return
        }
        let scaled = source.transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY))
            .transformed(by: CGAffineTransform(scaleX: 1280 / box.width, y: 591 / box.height))
        let rect = CGRect(x: 136,y: 180,width: 1008,height: 290)
        let masked = scaled.cropped(to: rect)
        var pixels = [UInt8](repeating: 0, count: 1280 * 591 * 4)
        let raw = pixels.withUnsafeMutableBufferPointer { buffer -> String in
            guard let base = buffer.baseAddress else { return "" }
            renderer.render(masked,toBitmap:base,rowBytes:5120,
                bounds:CGRect(x:0,y:0,width:1280,height:591),format:.BGRA8,
                colorSpace:CGColorSpaceCreateDeviceRGB())
            return String(cString:rc_screen(base))
        }
        let fields = raw.components(separatedBy:"|")
        guard fields.count == 7, fields.first == "play", !raw.contains("?") else {
            previous = []
            let status = raw == "settlement" ? "本局结算" : (fields.first == "stake" ? "选择加倍中" : "等待清晰牌面")
            publish(Frame(cards:[],counts:[],status:status))
            return
        }
        let values = Array(fields.dropFirst())
        defer { previous = values }
        guard values == previous else {
            publish(Frame(cards:[],counts:[],status:"等待稳定牌面"))
            return
        }
        publish(Frame(cards:Array(values.prefix(4)),counts:values.suffix(2).map { Int($0) ?? -1 }))
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        publish(Frame(cards: [], counts: [], status: "等待横屏牌桌"))
    }
    override func broadcastPaused() { publish(Frame(cards: [], counts: [], status: "广播暂停")) }
    override func broadcastFinished() {
        history.removeAll()
        publish(Frame(cards: [], counts: [], status: "广播已结束"))
    }
    private func publish(_ frame: Frame) {
        history.append(frame)
        history = Array(history.suffix(16))
        do { try Feed.save(history, "feed") }
        catch { finishBroadcastWithError(error) }
    }
    override func processSampleBuffer(_ buffer: CMSampleBuffer, with type: RPSampleBufferType) {
        guard type == .video, let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - last >= 0.25 else { return }
        last = now
        autoreleasepool {
            if Date().timeIntervalSince(revision) > 2 {
                let enabled = Feed.load(Bool.self,"templateEnabled") ?? false
                if enabled != templateEnabled { previous = []; templateEnabled = enabled }
                if let updated = Feed.load([Crop].self,"areas"), updated.count == 6 { areas = updated }
                revision = Date()
            }
            let raw = CMGetAttachment(buffer, key: RPVideoSampleOrientationKey as CFString,
                                      attachmentModeOut: nil) as? NSNumber
            let orient = CGImagePropertyOrientation(rawValue: raw?.uint32Value ?? 1) ?? .up
            let swapped = [5,6,7,8].contains(Int(orient.rawValue))
            guard (CVPixelBufferGetWidth(image) > CVPixelBufferGetHeight(image)) != swapped else {
                previous = []
                publish(Frame(cards: [], counts: [], status: "等待横屏牌桌"))
                return
            }
            if templateEnabled {
                matchTable(image,orient)
                return
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["zh-Hans","en-US"]
            request.minimumTextHeight = 0.019
            do {
                try VNImageRequestHandler(cvPixelBuffer: image, orientation: orient, options: [:]).perform([request])
                let detected = request.results ?? []
                let values = areas.enumerated().map { index, area -> String in
                    let strings = detected.filter {
                        area.rect.contains(CGPoint(x: $0.boundingBox.midX, y: $0.boundingBox.midY))
                    }.sorted { $0.boundingBox.minX < $1.boundingBox.minX }.compactMap {
                        $0.topCandidates(1).first
                    }.filter { $0.confidence >= 0.55 }.map { $0.string }
                    if index >= 4 {
                        let s = strings.joined().filter(\.isNumber)
                        if let n = Int(s), (0...16).contains(n) { return String(n) }
                        return ""
                    }
                    let text = strings.joined().ranks
                    if index != 0 && ["不出","不要","要不起","过","管不上"].contains(text) { return "-" }
                    return text.count <= 16 && text.allSatisfy { "3456789TJQKA2".contains($0) } ? text : ""
                }
                defer { previous = values }
                guard previous.count == 6 else { return }
                let stable = values.enumerated().map { previous[$0.offset] == $0.element ? $0.element : "" }
                // A player with no cards left may still have a visible last play.
                guard !stable[0].isEmpty || (!stable[1].isEmpty && stable[1] != "-") else {
                    publish(Frame(cards: [], counts: [], status: "等待稳定手牌"))
                    return
                }
                publish(Frame(cards: Array(stable.prefix(4)), counts: stable.suffix(2).map { Int($0) ?? -1 }))
            } catch {
                publish(Frame(cards: [], counts: [], status: "文字识别失败"))
            }
        }
    }
}
