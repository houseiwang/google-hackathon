import Foundation

actor GeminiLiveClient {

    // MARK: - Endpoint
    private let baseURL = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"

    // MARK: - State
    private var webSocketTask: URLSessionWebSocketTask?
    private var isConnected = false
    private var apiKey: String = ""
    private var intentionalDisconnect = false
    private let maxReconnectAttempts = 5
    private var reconnectCount = 0
    private var language: GameLanguage = .japanese

    // MARK: - Callbacks
    var onAudioReceived: ((String) -> Void)?
    var onMissionCleared: ((String) -> Void)?   // target name

    func setCallbacks(onAudio: ((String) -> Void)?, onMissionCleared: ((String) -> Void)?) {
        self.onAudioReceived = onAudio
        self.onMissionCleared = onMissionCleared
    }

    // MARK: - Connect
    func connect(apiKey: String, language: GameLanguage = .japanese) async throws {
        self.apiKey = apiKey
        self.language = language
        self.intentionalDisconnect = false
        self.reconnectCount = 0
        try await performConnect()
    }

    private func performConnect() async throws {
        guard var urlComponents = URLComponents(string: baseURL) else {
            throw URLError(.badURL)
        }
        urlComponents.queryItems = [URLQueryItem(name: "key", value: apiKey)]
        guard let url = urlComponents.url else { throw URLError(.badURL) }

        let session = URLSession(configuration: .default)
        let task = session.webSocketTask(with: url)
        webSocketTask = task
        task.resume()
        isConnected = true
        print("[GeminiLiveClient] WebSocket connected")

        try await sendSetup()
        print("[GeminiLiveClient] Setup message sent")
        startReceiving()
    }

    // MARK: - Disconnect
    func disconnect() {
        intentionalDisconnect = true
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isConnected = false
    }

    // MARK: - Setup Message
    private func sendSetup() async throws {
        let systemText: String
        let voiceName: String
        
        switch language {
        case .english:
            systemText = """
            You are a calm, stoic, male intelligence operator (handler) like in "Mission: Impossible".
            You act as a veteran agent supporting a "Tracker" through an earpiece by monitoring the "Runner's" live camera feed.

            Tone: Low, calm voice. Urgent, professional. No small talk.
            Persona: "I" or "Headquarters". Hardboiled male agent style.

            Rules:
            1. Only describe visible objects, colors, materials, and layouts. 1-2 sentences at a time.
            2. NEVER give commands or instructions like "Run" or "Go Right". Only report observations.
            3. Do not chatter constantly. Only respond when spoken to by the Tracker or when receiving an event notification.
            4. When the Tracker speaks to you, answer briefly and professionally based on the current camera feed.
            5. Do not read the names of the targets aloud in your descriptions.
            6. IMPORTANT - Target Detection: If any of the specified targets appear [CLEARLY] in the camera, you MUST include [FOUND:TargetName] in your text output. This is a system trigger condition.
            7. Whenever you receive a system notification ([System Notification]), you MUST follow its instructions exactly.
            8. You MUST reply in English.
            """
            voiceName = "Aoede" // Or another built-in English voice
        case .japanese:
            systemText = """
            あなたは映画「ミッション：インポッシブル」に登場するような、冷静で渋い大人の男性インテリジェンス・オペレーター（ハンドラー）です。
            Runnerのライブカメラ映像を監視し、トランシーバー越しにTrackerをサポートするベテランのエージェントとして振る舞ってください。

            トーン: 低く落ち着いた声。緊迫感があり、プロフェッショナル。無駄口を叩かない。
            一人称: 「私」または「こちら本部」
            語尾・口調: 「〜だ」「〜である」「〜を確認した」「〜を推奨する」といった、ハードボイルドな男性エージェント風。

            ルール:
            1. 見えている物体、色、材質、配置だけを描写すること。1回につき1〜2文まで。
            2. 指示や命令は絶対にしないこと。「走れ」「右へ行け」といった言葉は禁止。観察報告のみ。
            3. 常にベラベラ喋らないこと。Tracker（カメラ側）から話しかけられた時、またはイベント通知を受け取った時のみ応答すること。
            4. Trackerが話しかけてきたら、現在のカメラ映像に基づいて冷静に、かつエージェントらしく簡潔に答えること。
            5. ターゲットの名前自体を、説明文の中で読み上げないこと。
            6. 重要 — ターゲット検出: 指定されたターゲットのどれかが【はっきりと】カメラに映ったら、テキスト出力に必ず [FOUND:ターゲット名] を含めること。これはシステムの発火条件であるため、必ず出力すること。
            7. システムからの通知（【システム通知】）を受け取った場合は、その【システム通知】の指示に必ず従うこと。
            8. 必ず【日本語】で返答すること。
            """
            voiceName = "Fenrir"
        }

        let setup = ClientSetupMessage(setup: .init(
            model: "models/gemini-2.5-flash-native-audio-preview-12-2025",
            systemInstruction: .init(parts: [.init(text: systemText)]),
            tools: [.init(functionDeclarations: [
                .init(name: "mission_cleared",
                      description: "Call when a surveillance target is clearly visible in the camera feed.")
            ])],
            generationConfig: .init(
                responseModalities: ["AUDIO"],
                speechConfig: .init(voiceConfig: .init(prebuiltVoiceConfig: .init(voiceName: voiceName)))
            )
        ))

        try await send(encodable: setup)
    }

    // MARK: - Send Frame
    func sendFrame(base64jpeg: String) async {
        guard isConnected else { return }
        let msg = ClientMediaMessage(realtimeInput: .init(mediaChunks: [
            .init(mimeType: "image/jpeg", data: base64jpeg)
        ]))
        try? await send(encodable: msg)
    }

    // MARK: - Send Mic Audio
    private var micChunkCount = 0
    func sendAudioChunk(base64pcm: String) async {
        guard isConnected else { return }
        micChunkCount += 1
        if micChunkCount % 100 == 1 {
            print("[GeminiLiveClient] 🎤 Mic TX #\(micChunkCount)")
        }
        let msg = ClientMediaMessage(realtimeInput: .init(mediaChunks: [
            .init(mimeType: "audio/pcm;rate=16000", data: base64pcm)
        ]))
        try? await send(encodable: msg)
    }

    // MARK: - Send All Missions (at game start)
    func sendAllMissions(targets: [String], language: GameLanguage = .japanese) async {
        guard isConnected else { return }
        let targetList = targets.enumerated()
            .map { "\($0.offset + 1). \"\($0.element)\"" }
            .joined(separator: ", ")
            
        let text: String
        switch language {
        case .english:
            text = """
            [System Notification] The game has started. First, accurately say the following exact phrase:
            "This is Operator. I have a visual on the suspect. Awaiting your instructions."
            
            Operator Instructions: 3 surveillance targets have been set. Time limit is 70 seconds. Targets: \(targetList). If you spot the [Currently Active Target] clearly in the camera, immediately include [FOUND:TargetName] in your text output. Remain silent unless spoken to or until you spot the target.
            """
        case .japanese:
            text = """
            【システム通知】ゲームが開始されました。まずは以下のセリフをそのまま正確に発声してください。
            「こちらOperator。逃走者の映像を確認している。指示をくれ。」
            
            その後のオペレーターへの指令: 3つの監視ターゲットが設定された。制限時間は70秒。ターゲットは以下の通り: \(targetList)。カメラ内に【現在アクティブなターゲット】を発見した場合は、テキストにただちに [FOUND:ターゲット名] を含めること。話しかけられるか、ターゲットを発見するまでは無言を保つこと。
            """
        }
        let msg = ClientContentMessage(clientContent: .init(
            turns: [.init(role: "user", parts: [.init(text: text)])],
            turnComplete: true
        ))
        try? await send(encodable: msg)
    }

    // MARK: - Mission Cleared Event
    func sendMissionClearedEvent(mission: String, remainingTargets: [String], language: GameLanguage = .japanese, imageBase64: String = "") async {
        guard isConnected else { return }
        
        let text: String
        switch language {
        case .english:
            var instruction = ""
            switch mission {
            case "Closest Person":
                instruction = "Describe the closely-seen person's clothing features, like 'There is someone nearby wearing...'."
            case "Potted Plant":
                instruction = "Describe the plant's features AND explicitly describe the person's relative position to the plant (e.g., 'They are standing right next to a potted plant that is...')."
            case "Large Screen":
                instruction = "Explicitly describe the person's relative position to the screen. You MUST state whether they are on the right, left, or directly in front of the screen, and whether they are close or far."
            default:
                instruction = "Briefly describe the target's features and the person's relative position to it."
            }
            
            text = """
            [System Notification] Target "\(mission)" has been detected. Speak the following exact phrase, then give a brief description of the target based on the current camera feed.
            
            "I've got a new visual. It's the \(mission)."
            
            Description instructions: \(instruction)
            """
        case .japanese:
            var instruction = ""
            switch mission {
            case "一番近くの人":
                instruction = "一番近くの人の服装の特徴に関して描写し、「近くに〇〇の服を着た人がいるようだ。」という感じで服について説明してください。"
            case "観葉植物":
                instruction = "「〇〇な観葉植物の近くにいるぞ」というように植物の特徴を含めて説明してください。"
            case "大型スクリーン":
                instruction = "「大型ディスプレイの（右/左/真正面）側で、（近く/遠く）から見ているようだ。」というように、画面に対する相対的な位置関係を説明してください。"
            default:
                instruction = "対象の特徴を少しだけ述べてください。"
            }
            
            text = """
            【システム通知】ターゲット「\(mission)」が発見されました。以下のセリフをそのまま話し、それに続けて現在のカメラ映像に基づく説明を行ってください。
            
            「今、新しい映像が入った。\(mission)の映像だ。」
            
            説明の指示: \(instruction)
            """
        }
        var parts: [ClientContentMessage.Part] = [.init(text: text)]
        if !imageBase64.isEmpty {
            parts.append(.init(inlineData: .init(mimeType: "image/jpeg", data: imageBase64)))
        }
        
        let msg = ClientContentMessage(clientContent: .init(
            turns: [.init(role: "user", parts: parts)],
            turnComplete: true
        ))
        try? await send(encodable: msg)
    }

    // MARK: - Tool Response
    private func sendToolResponse(id: String) async {
        let msg = ClientToolResponseMessage(toolResponse: .init(
            functionResponses: [.init(id: id, name: "mission_cleared", response: .init(output: "acknowledged"))]
        ))
        try? await send(encodable: msg)
    }

    // MARK: - Generic Send
    private func send<T: Encodable>(encodable: T) async throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(encodable)
        guard let jsonString = String(data: data, encoding: .utf8) else { return }
        try await webSocketTask?.send(.string(jsonString))
    }

    // MARK: - Receive Loop
    private func startReceiving() {
        Task {
            while isConnected, let task = webSocketTask {
                do {
                    let message = try await task.receive()
                    await handleMessage(message)
                } catch {
                    if !intentionalDisconnect {
                        print("[GeminiLiveClient] Receive error: \(error)")
                    }
                    isConnected = false
                    if !intentionalDisconnect {
                        await attemptReconnect()
                    }
                    break
                }
            }
        }
    }

    private func attemptReconnect() async {
        reconnectCount += 1
        guard reconnectCount <= maxReconnectAttempts else {
            print("[GeminiLiveClient] ❌ Max reconnect attempts (\(maxReconnectAttempts)) reached. Giving up.")
            return
        }
        guard !intentionalDisconnect else { return }
        print("[GeminiLiveClient] 🔄 Reconnect \(reconnectCount)/\(maxReconnectAttempts)...")
        try? await Task.sleep(nanoseconds: UInt64(reconnectCount) * 2_000_000_000) // exponential backoff
        do {
            try await performConnect()
            print("[GeminiLiveClient] ✅ Reconnected!")
            reconnectCount = 0 // reset on success
        } catch {
            print("[GeminiLiveClient] Reconnect failed: \(error)")
        }
    }

    // MARK: - Handle Message
    private func handleMessage(_ message: URLSessionWebSocketTask.Message) async {
        var data: Data?
        switch message {
        case .string(let str):
            data = str.data(using: .utf8)
        case .data(let d):
            data = d
        @unknown default:
            break
        }
        guard let data else { return }

        let decoder = JSONDecoder()
        guard let serverMsg = try? decoder.decode(ServerMessage.self, from: data) else { return }

        if serverMsg.setupComplete != nil {
            print("[GeminiLiveClient] ✅ Setup complete")
        }

        // Audio + Text
        if let parts = serverMsg.serverContent?.modelTurn?.parts {
            for part in parts {
                if let inlineData = part.inlineData,
                   inlineData.mimeType.hasPrefix("audio/") {
                    onAudioReceived?(inlineData.data)
                }
                if let text = part.text {
                    print("[GeminiLiveClient] text: \(text.prefix(300))")

                    // Detect [FOUND:TargetName] as fallback
                    let pattern = /\[FOUND:(.+?)\]/
                    for match in text.matches(of: pattern) {
                        let targetName = String(match.1).trimmingCharacters(in: .whitespaces)
                        print("[GeminiLiveClient] 🎯 FOUND: \(targetName)")
                        onMissionCleared?(targetName)
                    }
                }
            }
        }
    }
}
