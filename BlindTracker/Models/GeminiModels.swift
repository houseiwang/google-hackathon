import Foundation

// MARK: - Client → Server

struct ClientSetupMessage: Encodable {
    let setup: SetupPayload

    struct SetupPayload: Encodable {
        let model: String
        let systemInstruction: SystemInstruction
        let tools: [ToolPayload]
        let generationConfig: GenerationConfig

        enum CodingKeys: String, CodingKey {
            case model
            case systemInstruction = "system_instruction"
            case tools
            case generationConfig = "generation_config"
        }
    }

    struct SystemInstruction: Encodable {
        let parts: [TextPart]
    }

    struct TextPart: Encodable {
        let text: String
    }

    struct ToolPayload: Encodable {
        let functionDeclarations: [FunctionDeclaration]
    }

    struct FunctionDeclaration: Encodable {
        let name: String
        let description: String
    }

    struct GenerationConfig: Encodable {
        let responseModalities: [String]
        let speechConfig: SpeechConfig

        enum CodingKeys: String, CodingKey {
            case responseModalities = "response_modalities"
            case speechConfig = "speech_config"
        }
    }

    struct SpeechConfig: Encodable {
        let voiceConfig: VoiceConfig

        enum CodingKeys: String, CodingKey {
            case voiceConfig = "voice_config"
        }
    }

    struct VoiceConfig: Encodable {
        let prebuiltVoiceConfig: PrebuiltVoiceConfig

        enum CodingKeys: String, CodingKey {
            case prebuiltVoiceConfig = "prebuilt_voice_config"
        }
    }

    struct PrebuiltVoiceConfig: Encodable {
        let voiceName: String

        enum CodingKeys: String, CodingKey {
            case voiceName = "voice_name"
        }
    }
}

struct ClientMediaMessage: Encodable {
    let realtimeInput: RealtimeInput

    struct RealtimeInput: Encodable {
        let mediaChunks: [MediaChunk]
    }

    struct MediaChunk: Encodable {
        let mimeType: String
        let data: String
    }
}

struct ClientContentMessage: Encodable {
    let clientContent: ClientContent

    struct ClientContent: Encodable {
        let turns: [Turn]
        let turnComplete: Bool
    }

    struct Turn: Encodable {
        let role: String
        let parts: [Part]
    }

    struct Part: Encodable {
        let text: String?
        let inlineData: InlineData?
        
        init(text: String? = nil, inlineData: InlineData? = nil) {
            self.text = text
            self.inlineData = inlineData
        }
    }

    struct InlineData: Encodable {
        let mimeType: String
        let data: String
    }
}

struct ClientToolResponseMessage: Encodable {
    let toolResponse: ToolResponsePayload

    struct ToolResponsePayload: Encodable {
        let functionResponses: [FunctionResponse]
    }

    struct FunctionResponse: Encodable {
        let id: String
        let name: String
        let response: ResponsePayload
    }

    struct ResponsePayload: Encodable {
        let output: String
    }
}

// MARK: - Server → Client

struct ServerMessage: Decodable {
    let serverContent: ServerContent?
    let toolCall: ToolCallPayload?
    let setupComplete: SetupComplete?

    enum CodingKeys: String, CodingKey {
        case serverContent = "serverContent"
        case toolCall = "toolCall"
        case setupComplete = "setupComplete"
    }

    struct SetupComplete: Decodable {}
}

struct ServerContent: Decodable {
    let modelTurn: ModelTurn?
    let turnComplete: Bool?

    enum CodingKeys: String, CodingKey {
        case modelTurn = "modelTurn"
        case turnComplete = "turnComplete"
    }

    struct ModelTurn: Decodable {
        let parts: [Part]
    }

    struct Part: Decodable {
        let inlineData: InlineData?
        let text: String?

        enum CodingKeys: String, CodingKey {
            case inlineData = "inlineData"
            case text
        }

        struct InlineData: Decodable {
            let mimeType: String
            let data: String

            enum CodingKeys: String, CodingKey {
                case mimeType = "mimeType"
                case data
            }
        }
    }
}

struct ToolCallPayload: Decodable {
    let functionCalls: [FunctionCall]

    enum CodingKeys: String, CodingKey {
        case functionCalls = "functionCalls"
    }

    struct FunctionCall: Decodable {
        let id: String
        let name: String
    }
}
