import ReplayKit
import Vision
import Accelerate
import CoreMedia

/// Runs while the screen broadcast is on. Every ~0.6 s it reads the English text on screen
/// (Apple's on-device text recognition), sorts it into dialogue / phone / book / ..., translates
/// what is new, and hands it to the ترجمان app, which shows it in the floating window.
final class SampleHandler: RPBroadcastSampleHandler {
    private let work = DispatchQueue(label: "tarjuman.ocr", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false
    private var last = Date.distantPast
    private let stabilizer = Stabilizer()
    private let translator = Translator()
    private let link = Sender()

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        link.start()
        link.send(Packet(event: .started))
    }

    override func broadcastPaused() { link.send(Packet(event: .status, message: "paused")) }
    override func broadcastResumed() { link.send(Packet(event: .status, message: "resumed")) }

    override func broadcastFinished() {
        link.send(Packet(event: .stopped))
        link.stop()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with type: RPSampleBufferType) {
        guard type == .video else { return }
        let now = Date()
        lock.lock()
        if busy || now.timeIntervalSince(last) < 0.6 { lock.unlock(); return }
        busy = true; last = now
        lock.unlock()

        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer),
              let small = Luma.downscale(pixels, maxSide: 1600) else { done(); return }
        let orientation = Self.orientation(of: sampleBuffer)
        work.async { [weak self] in
            self?.read(small, orientation)
            self?.done()
        }
    }

    private func done() { lock.lock(); busy = false; lock.unlock() }

    private func read(_ image: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["en-US"]
        request.minimumTextHeight = 0.012
        let handler = VNImageRequestHandler(cvPixelBuffer: image, orientation: orientation, options: [:])
        do { try handler.perform([request]) } catch { return }
        let lines: [TextLine] = (request.results ?? []).compactMap { obs in
            guard let best = obs.topCandidates(1).first else { return nil }
            let b = obs.boundingBox  // Vision: 0...1, origin bottom-left
            return TextLine(best.string, x: Double(b.minX), y: Double(1 - b.maxY), w: Double(b.width), h: Double(b.height),
                            confidence: Double(best.confidence))
        }
        let fresh = stabilizer.accept(Classifier.classify(lines))
        for block in fresh {
            Task { [translator, link] in
                do {
                    let t = try await translator.translate(block)
                    link.send(Packet(event: .translation, translation: t))
                } catch {
                    link.send(Packet(event: .status, message: "translate-failed"))
                }
            }
        }
    }

    static func orientation(of sb: CMSampleBuffer) -> CGImagePropertyOrientation {
        if let n = CMGetAttachment(sb, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
           let o = CGImagePropertyOrientation(rawValue: n.uint32Value) {
            return o
        }
        return .up
    }
}

/// Makes a small grey copy of the frame. Text reading only needs brightness, and a small copy keeps
/// the extension far under iOS's 50 MB memory limit for broadcast extensions.
enum Luma {
    static func downscale(_ src: CVPixelBuffer, maxSide: Int) -> CVPixelBuffer? {
        CVPixelBufferLockBaseAddress(src, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(src, .readOnly) }
        let format = CVPixelBufferGetPixelFormatType(src)
        let planar = CVPixelBufferIsPlanar(src)
        let w = planar ? CVPixelBufferGetWidthOfPlane(src, 0) : CVPixelBufferGetWidth(src)
        let h = planar ? CVPixelBufferGetHeightOfPlane(src, 0) : CVPixelBufferGetHeight(src)
        let scale = min(1, Double(maxSide) / Double(max(w, h)))
        let ow = max(1, Int(Double(w) * scale)), oh = max(1, Int(Double(h) * scale))

        var out: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, ow, oh, kCVPixelFormatType_OneComponent8, attrs, &out) == kCVReturnSuccess,
              let dst = out else { return nil }
        CVPixelBufferLockBaseAddress(dst, [])
        defer { CVPixelBufferUnlockBaseAddress(dst, []) }
        var d = vImage_Buffer(data: CVPixelBufferGetBaseAddress(dst), height: vImagePixelCount(oh), width: vImagePixelCount(ow),
                              rowBytes: CVPixelBufferGetBytesPerRow(dst))

        if planar {
            // 420 YpCbCr: plane 0 is already brightness
            var s = vImage_Buffer(data: CVPixelBufferGetBaseAddressOfPlane(src, 0), height: vImagePixelCount(h),
                                  width: vImagePixelCount(w), rowBytes: CVPixelBufferGetBytesPerRowOfPlane(src, 0))
            guard vImageScale_Planar8(&s, &d, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return nil }
            return dst
        }
        guard format == kCVPixelFormatType_32BGRA else { return nil }
        // BGRA: scale, then turn into one brightness channel
        var tmpData = [UInt8](repeating: 0, count: ow * oh * 4)
        return tmpData.withUnsafeMutableBytes { raw -> CVPixelBuffer? in
            var s = vImage_Buffer(data: CVPixelBufferGetBaseAddress(src), height: vImagePixelCount(h), width: vImagePixelCount(w),
                                  rowBytes: CVPixelBufferGetBytesPerRow(src))
            var t = vImage_Buffer(data: raw.baseAddress, height: vImagePixelCount(oh), width: vImagePixelCount(ow), rowBytes: ow * 4)
            guard vImageScale_ARGB8888(&s, &t, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return nil }
            // B, G, R, A weights (x/256): 0.11, 0.59, 0.30
            let matrix: [Int16] = [29, 151, 77, 0]
            guard vImageMatrixMultiply_ARGB8888ToPlanar8(&t, &d, matrix, 256, nil, 0, vImage_Flags(kvImageNoFlags)) == kvImageNoError
            else { return nil }
            return dst
        }
    }
}
