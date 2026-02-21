import Foundation
import UIKit

/// Independent mission target detector using Gemini REST API (generateContent).
/// Analyzes camera frames separately from the Live API audio stream.
actor MissionDetector {

    private let baseURL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
    private var apiKey: String = ""
    private var targets: [String] = []
    private var isRunning = false
    private var detectionTask: Task<Void, Never>?
    private var language: GameLanguage = .japanese

    // Callback when a target is detected (targetName, base64Image)
    var onTargetDetected: ((String, String) -> Void)?

    // The latest frame to analyze (set from camera callback)
    private var latestFrame: String?

    func configure(apiKey: String, targets: [String], language: GameLanguage = .japanese, onDetected: @escaping (String, String) -> Void) {
        self.apiKey = apiKey
        self.targets = targets
        self.language = language
        self.onTargetDetected = onDetected
    }

    func updateFrame(base64jpeg: String) {
        latestFrame = base64jpeg
    }

    func updateTargets(_ newTargets: [String]) {
        self.targets = newTargets
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        detectionTask = Task {
            while isRunning && !Task.isCancelled {
                if let frame = latestFrame {
                    await analyzeFrame(frame)
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000) // Check every 1s
            }
        }
    }

    func stop() {
        isRunning = false
        detectionTask?.cancel()
        detectionTask = nil
        latestFrame = nil
    }

    private func analyzeFrame(_ base64jpeg: String) async {
        guard !targets.isEmpty else { return }

        let targetList = targets.map { "\"\($0)\"" }.joined(separator: ", ")
        
        let prompt: String
        switch language {
        case .english:
            prompt = """
            Carefully observe this image. Which of the following objects are clearly visible? Target list: \(targetList)

            Only if a target object is clearly (without a doubt) visible, output its name exactly as it appears in the list, separated by commas.
            Example: Red Chair, Potted Plant
            If none are visible, output exactly: "None".
            Do not include objects that are only partially visible, blurry, or uncertain. Only include what you are confident about.
            """
        case .japanese:
            prompt = """
            この画像を注意深く観察してください。次のオブジェクトのうち、はっきりと見えているものはどれですか？対象のリスト: \(targetList)

            対象のオブジェクトが明確に（疑いの余地なく）見えている場合のみ、その名前をカンマ区切りでそのまま出力してください。
            回答例: 赤い椅子, 観葉植物
            一つも見えない場合は、必ず「なし」とだけ出力してください。
            部分的しか見えない、ぼやけている、あるいは確信が持てないオブジェクトは含めないでください。確信できるものだけを含めてください。
            """
        }

        let requestBody: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt],
                        [
                            "inline_data": [
                                "mime_type": "image/jpeg",
                                "data": base64jpeg
                            ]
                        ]
                    ]
                ]
            ],
            "generation_config": [
                "temperature": 0.1
            ]
        ]

        guard let url = URL(string: "\(baseURL)?key=\(apiKey)") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 10

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                print("[MissionDetector] ❌ No HTTP Response")
                return
            }
            if httpResponse.statusCode != 200 {
                let errorStr = String(data: data, encoding: .utf8) ?? ""
                print("[MissionDetector] ❌ HTTP \(httpResponse.statusCode): \(errorStr)")
                return
            }

            // Parse response
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let candidates = json["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let text = parts.first?["text"] as? String else {
                return
            }

            print("[MissionDetector] Response: \(text)")

            // Extract JSON array from response
            let foundTargets = parseTargets(from: text)
            for target in foundTargets {
                print("[MissionDetector] 🎯 Detected: \(target)")
                onTargetDetected?(target, base64jpeg)
            }

        } catch {
            // Silently fail — will retry on next cycle
        }
    }

    private func parseTargets(from text: String) -> [String] {
        var found: [String] = []
        for target in targets {
            // Case insensitive match within the text output
            if text.localizedCaseInsensitiveContains(target) {
                found.append(target)
            }
        }
        return found
    }
}
