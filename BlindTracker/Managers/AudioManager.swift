import AVFoundation
import Foundation

class AudioManager: ObservableObject {

    // MARK: - Engine
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                             sampleRate: 24000,
                                             channels: 1,
                                             interleaved: true)!

    // Gemini Live API expects 16kHz PCM for microphone input
    private let micSampleRate: Double = 16000

    // Cached mic converter (created once in startMicCapture)
    private var micConverter: AVAudioConverter?

    // MARK: - Mic callback → GeminiLiveClient
    var onMicAudioCaptured: ((String) -> Void)?

    // MARK: - Init
    init() {
        setupAudioSession()
        setupEngine()
    }

    // MARK: - Audio Session (Bluetooth priority)
    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord,
                                    mode: .default,
                                    options: [.allowBluetooth, .allowBluetoothA2DP])
            try session.setPreferredIOBufferDuration(0.005) // 5ms for low latency
            try session.setActive(true)
        } catch {
            print("[AudioManager] Session error: \(error)")
        }
    }

    // MARK: - Engine Setup
    private func setupEngine() {
        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: outputFormat)
        do {
            try engine.start()
        } catch {
            print("[AudioManager] Engine start error: \(error)")
        }
    }

    // MARK: - Start Mic Capture
    func startMicCapture() {
        let session = AVAudioSession.sharedInstance()

        // Re-activate session to ensure input is configured
        try? session.setCategory(.playAndRecord,
                                  mode: .default,
                                  options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker])
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)

        let hwSampleRate = session.sampleRate > 0 ? session.sampleRate : 48000.0
        print("[AudioManager] 🎙️ AVAudioSession sampleRate: \(hwSampleRate) Hz")

        guard let tapFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                            sampleRate: hwSampleRate,
                                            channels: 1,
                                            interleaved: false) else {
            print("[AudioManager] ⚠️ Failed to create tap format")
            return
        }

        if engine.isRunning { engine.stop() }

        // Always remove existing tap first (prevents crash on 2nd game)
        engine.inputNode.removeTap(onBus: 0)

        // Re-attach playerNode in case engine was fully torn down
        if !engine.attachedNodes.contains(playerNode) {
            engine.attach(playerNode)
        }
        engine.connect(playerNode, to: engine.mainMixerNode, format: outputFormat)

        let inputNode = engine.inputNode

        // Cache converter (expensive to create per-callback)
        if let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                            sampleRate: micSampleRate,
                                            channels: 1,
                                            interleaved: true) {
            micConverter = AVAudioConverter(from: tapFormat, to: targetFormat)
        }

        // 512 frames ≈ 10ms at 48kHz for minimum latency
        inputNode.installTap(onBus: 0, bufferSize: 512, format: tapFormat) { [weak self] buffer, _ in
            guard let self, let converter = self.micConverter else { return }

            let ratio = self.micSampleRate / hwSampleRate
            let outFrames = AVAudioFrameCount(max(1, Double(buffer.frameLength) * ratio))
            guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: converter.outputFormat,
                                                          frameCapacity: outFrames) else { return }

            var error: NSError?
            converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }

            guard error == nil, convertedBuffer.frameLength > 0,
                  let int16Data = convertedBuffer.int16ChannelData else { return }

            let byteCount = Int(convertedBuffer.frameLength) * 2
            let data = Data(bytes: int16Data[0], count: byteCount)
            self.onMicAudioCaptured?(data.base64EncodedString())
        }

        do {
            try engine.start()
            playerNode.play()
            print("[AudioManager] 🎙️ Mic capture started at \(hwSampleRate) Hz")
        } catch {
            print("[AudioManager] Engine restart error: \(error)")
        }
    }

    func stopMicCapture() {
        engine.inputNode.removeTap(onBus: 0)
        print("[AudioManager] 🎙️ Mic capture stopped")
    }

    // MARK: - Enqueue PCM (Gemini → Speaker)
    func enqueue(base64PCM: String) {
        guard let data = Data(base64Encoded: base64PCM, options: .ignoreUnknownCharacters),
              data.count > 0 else { return }

        let frameCount = data.count / 2
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: outputFormat,
                                           frameCapacity: AVAudioFrameCount(frameCount)) else { return }

        buffer.frameLength = AVAudioFrameCount(frameCount)
        data.withUnsafeBytes { rawPtr in
            guard let int16Ptr = rawPtr.bindMemory(to: Int16.self).baseAddress,
                  let channelData = buffer.int16ChannelData else { return }
            channelData[0].update(from: int16Ptr, count: frameCount)
        }

        if !playerNode.isPlaying { playerNode.play() }
        playerNode.scheduleBuffer(buffer, completionHandler: nil)
    }

    // MARK: - Stop
    func stop() {
        if engine.isRunning {
            playerNode.stop()
            engine.stop()
        }
        stopMicCapture()
    }
}
