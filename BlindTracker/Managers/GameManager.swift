import Foundation
import Combine
import UIKit

@MainActor
class GameManager: ObservableObject {

    // MARK: - Published State
    @Published var currentState: GameState = .title
    @Published var timeRemaining: Int = 70
    @Published var language: GameLanguage = .japanese
    @Published var missionTargets: [String] = []
    @Published var missionCleared: [Bool] = [false, false, false]

    // Determine the active phase index (0: 70-51s, 1: 50-31s, 2: 30-11s, 3: 10-0s margin)
    var activeMissionIndex: Int {
        if timeRemaining > 50 { return 0 }
        if timeRemaining > 30 { return 1 }
        if timeRemaining > 10 { return 2 }
        return 3
    }

    var clearedCount: Int { missionCleared.filter { $0 }.count }
    var allCleared: Bool { missionCleared.allSatisfy { $0 } }

    // MARK: - Managers
    let cameraManager = CameraManager()
    let audioManager = AudioManager()
    let geminiClient = GeminiLiveClient()
    let missionDetector = MissionDetector()

    // MARK: - Private
    private var timerTask: Task<Void, Never>?
    private var narrationTask: Task<Void, Never>?
    private var apiKey: String = ""

    // MARK: - Haptic
    private let hapticGenerator = UINotificationFeedbackGenerator()

    // MARK: - Start
    func startGame(apiKey: String) {
        self.apiKey = apiKey
        
        switch language {
        case .english:
            missionTargets = ["Large Screen", "Potted Plant", "Closest Person"]
        case .japanese:
            missionTargets = ["大型スクリーン", "観葉植物", "一番近くの人"]
        }
        
        missionCleared = Array(repeating: false, count: missionTargets.count)
        timeRemaining = 70
        currentState = .ready

        Task {
            // Connect WebSocket (for audio narration)
            do {
                try await geminiClient.connect(apiKey: apiKey, language: language)
            } catch {
                print("[GameManager] Gemini connect error: \(error)")
            }

            // Setup callbacks for Live API
            await geminiClient.setCallbacks(
                onAudio: { [weak self] base64 in
                    self?.audioManager.enqueue(base64PCM: base64)
                },
                onMissionCleared: { [weak self] targetName in
                    Task { @MainActor [weak self] in
                        self?.handleMissionCleared(targetName: targetName)
                    }
                }
            )

            // Setup MissionDetector (independent target detection via REST API)
            await missionDetector.configure(
                apiKey: apiKey,
                targets: missionTargets,
                language: language,
                onDetected: { [weak self] targetName, base64jpeg in
                    Task { @MainActor [weak self] in
                        self?.handleMissionCleared(targetName: targetName, base64jpeg: base64jpeg)
                    }
                }
            )

            // Start camera — send frames to BOTH Live API and MissionDetector
            cameraManager.requestPermissionAndSetup()
            cameraManager.onFrameCaptured = { [weak self] base64 in
                guard let self else { return }
                Task {
                    await self.geminiClient.sendFrame(base64jpeg: base64)
                    await self.missionDetector.updateFrame(base64jpeg: base64)
                }
            }

            // Start mic capture (Tracker's voice → Gemini)
            audioManager.onMicAudioCaptured = { [weak self] base64 in
                guard let self else { return }
                Task { await self.geminiClient.sendAudioChunk(base64pcm: base64) }
            }
            audioManager.startMicCapture()

            // Wait for user to tap start button to trigger audio start delay
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            currentState = .playing

            // Tell operator about the mission (for narration context)
            await geminiClient.sendAllMissions(targets: missionTargets, language: language)

            // Start independent target detection with only the FIRST target active
            if !missionTargets.isEmpty {
                await missionDetector.updateTargets([missionTargets[0]])
            }
            await missionDetector.start()

            // Start 60-second timer
            startTimer()
        }
    }

    // MARK: - Timer (70 seconds total, divided into 3x20s phases + 10s margin)
    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task {
            var lastPhase = activeMissionIndex

            while timeRemaining > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                timeRemaining -= 1

                // Phase transition check
                let currentPhase = activeMissionIndex
                if currentPhase != lastPhase {
                    lastPhase = currentPhase
                    // Update detector to only look for the new active target
                    if currentPhase < missionTargets.count {
                        await missionDetector.updateTargets([missionTargets[currentPhase]])
                    } else {
                        // 10s margin: clear targets so we stop detecting
                        await missionDetector.updateTargets([])
                    }
                }
            }
            if timeRemaining <= 0 && !Task.isCancelled {
                // Game Over: Runner wins if all 3 targets were found during their phases
                endGame(winner: allCleared ? .runner : .tracker)
            }
        }
    }

    // MARK: - Mission Cleared Handler (from MissionDetector)
    private func handleMissionCleared(targetName: String, base64jpeg: String = "") {
        let currentIndex = activeMissionIndex
        guard currentIndex < missionTargets.count else { return }

        // Only accept if the detected target matches the CURRENT phase's target
        let activeTarget = missionTargets[currentIndex]
        guard !missionCleared[currentIndex] else { return }

        if targetName.localizedCaseInsensitiveContains(activeTarget) ||
           activeTarget.localizedCaseInsensitiveContains(targetName) {

            missionCleared[currentIndex] = true
            hapticGenerator.notificationOccurred(.success)
            print("[GameManager] ✅ Phase \(currentIndex + 1) cleared: \(activeTarget)")

            // Notify operator (for frustration audio)
            let remaining = missionTargets.enumerated()
                .filter { !missionCleared[$0.offset] }
                .map { $0.element }
            Task {
                await geminiClient.sendMissionClearedEvent(
                    mission: activeTarget,
                    remainingTargets: remaining,
                    language: language,
                    imageBase64: base64jpeg
                )
            }

            // Stop looking for targets until the next phase starts
            Task {
                await missionDetector.updateTargets([])
            }
            
            // Note: We no longer end the game early here.
        }
    }

    // MARK: - Tracker Caught
    func trackerCaughtRunner() {
        endGame(winner: .tracker)
    }

    // MARK: - End
    private func endGame(winner: Winner) {
        timerTask?.cancel()
        narrationTask?.cancel()
        cameraManager.stop()
        audioManager.stop()
        Task {
            await missionDetector.stop()
            await geminiClient.disconnect()
        }
        currentState = .result(winner: winner)
    }

    // MARK: - Restart
    func resetToTitle() {
        timerTask?.cancel()
        narrationTask?.cancel()
        cameraManager.stop()
        audioManager.stop()
        Task {
            await missionDetector.stop()
            await geminiClient.disconnect()
        }
        currentState = .title
        timeRemaining = 70
        missionCleared = Array(repeating: false, count: missionTargets.count)
    }
}
