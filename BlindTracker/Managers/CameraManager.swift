import AVFoundation
import UIKit
import Combine

class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {

    // MARK: - Published
    @Published var isRunning = false
    @Published var permissionGranted = false

    // MARK: - Session
    let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.blindtracker.camera.session")
    private let processingQueue = DispatchQueue(label: "com.blindtracker.camera.processing", qos: .userInitiated)

    // MARK: - Frame throttle (4 fps)
    private var lastFrameTime: Date = .distantPast
    private let frameInterval: TimeInterval = 0.25

    // MARK: - Callback to GeminiLiveClient
    var onFrameCaptured: ((String) -> Void)?

    // MARK: - Setup
    private var isConfigured = false

    func requestPermissionAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permissionGranted = true
            sessionQueue.async { self.configureAndStart() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async { self?.permissionGranted = granted }
                if granted { self?.sessionQueue.async { self?.configureAndStart() } }
            }
        default:
            DispatchQueue.main.async { self.permissionGranted = false }
        }
    }

    private func configureAndStart() {
        if !isConfigured {
            session.beginConfiguration()
            session.sessionPreset = .medium

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                session.commitConfiguration()
                return
            }
            session.addInput(input)

            videoOutput.setSampleBufferDelegate(self, queue: processingQueue)
            videoOutput.alwaysDiscardsLateVideoFrames = true
            guard session.canAddOutput(videoOutput) else {
                session.commitConfiguration()
                return
            }
            session.addOutput(videoOutput)
            session.commitConfiguration()
            isConfigured = true
        }

        if !session.isRunning {
            session.startRunning()
        }
        DispatchQueue.main.async { self.isRunning = true }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = Date()
        guard now.timeIntervalSince(lastFrameTime) >= frameInterval else { return }
        lastFrameTime = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let base64 = self.encodeFrame(pixelBuffer)
            self.onFrameCaptured?(base64)
        }
    }

    // MARK: - Encode
    private func encodeFrame(_ pixelBuffer: CVPixelBuffer) -> String {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return "" }

        let uiImage = UIImage(cgImage: cgImage)
        let resized = resize(uiImage, maxSide: 768)
        guard let jpegData = resized.jpegData(compressionQuality: 0.8) else { return "" }
        return jpegData.base64EncodedString()
    }

    private func resize(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let ratio = min(maxSide / size.width, maxSide / size.height)
        guard ratio < 1 else { return image }
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
