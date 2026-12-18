import AVFoundation
import CoreImage
import ImageIO
import QuartzCore
import Vision

/// Resultado da análise de um quadro.
struct FrameResult {
    let personCount: Int
    let bestConfidence: Float
    let luma: Double      // brilho médio da cena, 0...1
    let jpeg: Data?       // só preenchido quando há pessoa
}

/// Captura a câmera traseira e roda o detector de pessoas do iOS (Vision, rede neural no próprio aparelho)
/// duas vezes por segundo.
final class CameraManager: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    var onFrame: ((FrameResult) -> Void)?

    private let sessionQueue = DispatchQueue(label: "vigia.session")
    private let videoQueue = DispatchQueue(label: "vigia.video")
    private let output = AVCaptureVideoDataOutput()
    private let ciContext = CIContext()
    private let humanRequest: VNDetectHumanRectanglesRequest = {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        return request
    }()
    private var configured = false

    // Acessados somente na videoQueue
    private let analysisInterval: CFTimeInterval = 0.5
    private var lastAnalysis: CFTimeInterval = 0
    private var minConfidence: Float = 0.5
    private var pendingSnapshots: [UUID: (Data?) -> Void] = [:]

    func setMinConfidence(_ value: Float) {
        videoQueue.async { self.minConfidence = value }
    }

    func start() {
        sessionQueue.async {
            if !self.configured { self.configure() }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func restart() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            if !self.configured { self.configure() }
            self.session.startRunning()
        }
    }

    /// Captura uma foto do próximo quadro (ou nil se a câmera não responder em 3 s).
    func snapshot() async -> Data? {
        await withCheckedContinuation { continuation in
            requestSnapshot { continuation.resume(returning: $0) }
        }
    }

    private func requestSnapshot(_ completion: @escaping (Data?) -> Void) {
        let id = UUID()
        videoQueue.async { self.pendingSnapshots[id] = completion }
        videoQueue.asyncAfter(deadline: .now() + 3) {
            if let callback = self.pendingSnapshots.removeValue(forKey: id) { callback(nil) }
        }
    }

    // MARK: - Configuração

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)

        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)

        if let connection = output.connection(with: .video), connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        configureDevice(device)
        configured = true
    }

    /// Limita a 10 fps (menos calor) e deixa a câmera baixar o fps no escuro para expor mais.
    private func configureDevice(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if let range = device.activeFormat.videoSupportedFrameRateRanges
                .first(where: { $0.minFrameRate <= 10 && 10 <= $0.maxFrameRate }) {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 10)
                device.activeVideoMaxFrameDuration = range.maxFrameDuration
            }
            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = true
            }
            device.unlockForConfiguration()
        } catch {
            // Sem ajuste fino; a câmera segue com o padrão.
        }
    }

    // MARK: - Quadros

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        let wantSnapshot = !pendingSnapshots.isEmpty
        let dueForAnalysis = now - lastAnalysis >= analysisInterval
        guard wantSnapshot || dueForAnalysis,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        if wantSnapshot {
            let jpeg = makeJPEG(pixelBuffer)
            let callbacks = pendingSnapshots
            pendingSnapshots.removeAll()
            callbacks.values.forEach { $0(jpeg) }
        }
        guard dueForAnalysis else { return }
        lastAnalysis = now

        let luma = averageLuma(pixelBuffer)
        var count = 0
        var best: Float = 0
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([humanRequest])
            let people = (humanRequest.results ?? []).filter { $0.confidence >= minConfidence }
            count = people.count
            best = people.map { $0.confidence }.max() ?? 0
        } catch {
            // Falha pontual do Vision: trata como quadro sem pessoa.
        }
        let jpeg = count > 0 ? makeJPEG(pixelBuffer) : nil
        onFrame?(FrameResult(personCount: count, bestConfidence: best, luma: luma, jpeg: jpeg))
    }

    private func makeJPEG(_ pixelBuffer: CVPixelBuffer) -> Data? {
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        let longest = max(image.extent.width, image.extent.height)
        let scale = longest > 0 ? min(1.0, 1024.0 / longest) : 1.0
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return ciContext.jpegRepresentation(
            of: scaled,
            colorSpace: colorSpace,
            options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.7]
        )
    }

    /// Média do plano de luminância (Y), amostrando 1 a cada 16 pixels.
    private func averageLuma(_ pixelBuffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard CVPixelBufferGetPlaneCount(pixelBuffer) > 0,
              let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return 0 }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let pointer = base.assumingMemoryBound(to: UInt8.self)
        var sum = 0
        var samples = 0
        var y = 0
        while y < height {
            var x = 0
            while x < width {
                sum += Int(pointer[y * bytesPerRow + x])
                samples += 1
                x += 16
            }
            y += 16
        }
        return samples > 0 ? Double(sum) / Double(samples) / 255.0 : 0
    }
}
