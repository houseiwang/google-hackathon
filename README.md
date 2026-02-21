Product Requirement Document (PRD): "The Blind Tracker"
1. Project Overview

App Name: The Blind Tracker

Platform: iOS (iPhone)

Target iOS Version: iOS 16.0+

Concept: 1台のiPhoneを使った1対1の非対称ローカルマルチプレイゲーム。

Roles:

Runner (逃走者): iPhoneを持ち、画面に表示されるお題（ミッション）の写真を撮りながら逃げる。

Tracker (追跡者): iPhoneに接続されたBluetoothイヤホンを装着し、画面は見ない。Geminiからの音声実況（Runnerの視界情報）を頼りにRunnerを見つけ出し、60秒以内に捕まえる。

2. Tech Stack & Frameworks

UI Framework: SwiftUI

Concurrency: Swift Concurrency (async/await, Task)

Media Handling: AVFoundation (AVCaptureSession for Camera, AVAudioEngine for Audio playback)

Network / API: URLSessionWebSocketTask (Gemini Multimodal Live APIへの接続)

JSON Parsing: Codable

3. Game Flow & State Machine

アプリは以下の GameState enum で状態管理を行う。

.title: タイトル画面。スタートボタンとAPIキー入力フィールド。

.ready: カウントダウン（3, 2, 1）と役割確認。WebSocket接続の初期化。

.playing: ゲーム本体（制限時間60秒）。

Runner向けに現在のミッション（例："Find a green plant"）を表示。

Gemini APIへカメラフレームを継続送信。

Gemini APIからの音声ストリームを再生。

ミッションクリア（Tool Call）を検知したらミッション更新。

.result: 結果画面（Trackerの勝ち、またはRunnerの逃げ切り）。

4. Core Modules Specification

Antigravityは以下のクラス・モジュール構成で実装すること。

4.1. CameraManager (ObservableObject)

役割: アウトカメラ（広角）からの映像取得。

要件:

AVCaptureSession をセットアップ。

AVCaptureVideoDataOutput でフレームを取得し、毎秒1〜2フレーム程度（1fps〜2fps）に間引く。

フレームをリサイズ（長辺512px程度）し、JPEG圧縮（quality: 0.6）してBase64文字列に変換。

変換したBase64文字列を GeminiLiveClient に渡す。

4.2. AudioManager (ObservableObject)

役割: Geminiから送られてくるPCM音声データのストリーミング再生。

要件:

AVAudioEngine および AVAudioPlayerNode を使用。

Gemini APIから受信したBase64エンコードされた音声データ（通常は 24kHz PCM）をデコードし、AVAudioPCMBuffer に変換して再生キューに入れる。

Bluetoothイヤホンへの出力を優先するよう AVAudioSession を設定 (.playAndRecord, .bluetoothA2DP options).

4.3. GeminiLiveClient (Actor or ObservableObject)

役割: Gemini Multimodal Live APIとのWebSocket通信管理。

Endpoint: wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiWriteGenerateContent?key={API_KEY}

要件:

URLSessionWebSocketTask による接続管理（Connect/Disconnect/Send/Receive）。

Setup Message (初回接続時):

System Instruction: "You are an operator in a spy game. Look at the camera feed from the 'Runner' and provide thrilling real-time audio commentary in Japanese to help the 'Tracker' find them. Do not mention the mission target directly."

Tools: mission_cleared というFunction Callingを定義。

Send (Client -> Server):

CameraManager から受け取った画像フレームを realtimeInput メッセージとして送信。

ミッションが切り替わった際、clientContent として新しいミッションの指示（"Current mission: Find a Red Chair"）をテキストで送信。

Receive (Server -> Client):

serverContent.modelTurn.parts.inlineData: 音声データ。AudioManagerに渡す。

toolCall: mission_cleared が呼ばれた場合、GameManager に通知し、toolResponse を返す。

4.4. GameManager (ObservableObject)

役割: 全体のゲームロジックとタイマー管理。

プロパティ:

@Published var currentState: GameState

@Published var timeRemaining: Int = 60

@Published var currentMission: String

@Published var missionList: [String] (例: ["観葉植物", "赤い椅子", "PCの裏のステッカー"])

メソッド:

startGame(): 状態を .playing にし、タイマー起動。

onMissionCleared(toolCall: ToolCall): Geminiからクリア判定が来たら、次のミッションに進む。すべてクリアしたらRunner勝利で .result へ。

trackerCaughtRunner(): UI上のボタンタップで呼ばれ、Tracker勝利で .result へ。

5. Gemini API Data Structures (JSON)

AgentはWebSocketでやり取りする以下のJSON構造をSwiftの Codable 構造体として定義すること。

Setup Message (Client -> Server)
code
JSON
download
content_copy
expand_less
{
  "setup": {
    "model": "models/gemini-2.0-flash-exp",
    "systemInstruction": {
      "parts": [{ "text": "You are a spy game operator..." }]
    },
    "tools": [
      {
        "functionDeclarations": [
          {
            "name": "mission_cleared",
            "description": "Call this function immediately when the requested mission target is clearly visible in the camera feed."
          }
        ]
      }
    ]
  }
}
Media Input (Client -> Server)
code
JSON
download
content_copy
expand_less
{
  "realtimeInput": {
    "mediaChunks": [
      {
        "mimeType": "image/jpeg",
        "data": "<BASE64_IMAGE_DATA>"
      }
    ]
  }
}
Server Response Handling

サーバーからのレスポンスは以下のキーを監視し、分岐処理を実装すること。

serverContent -> 音声再生またはテキスト取得

toolCall -> ミッションクリア判定の発火

6. UI / Views Specification

シンプルでダークテーマなスパイ風UIを作成すること。

ContentView: GameManager.currentState に応じてViewを切り替える。

TitleView: アプリタイトル、APIキー入力TextField、Startボタン。

PlayingView:

背景: CameraManager が提供するリアルタイムのカメラプレビュー。

上部: 残り時間の巨大なカウントダウンタイマー（60〜0）。

中央: Runner向けの現在のミッション表示（例："MISSION: 観葉植物を撮影せよ"）。目立つフォントで。

下部: TrackerがRunnerを捕まえた時にタップする「CAUGHT (捕まえた)」ボタン（Trackerは見えないため、画面下部全体を巨大な透明ボタンとして配置するか、物理的な音量ボタン等で代用するUIが望ましい）。

7. Implementation Guidelines for Antigravity

Phase 1: AVFoundation を用いたカメラとオーディオの基盤実装（CameraManager, AudioManager）。

Phase 2: URLSessionWebSocketTask を用いた GeminiLiveClient の実装と Codable モデルの定義。

Phase 3: GameManager と SwiftUI 뷰の構築。

Error Handling: WebSocketの切断や、カメラ・マイクの権限エラー（Info.plistの NSCameraUsageDescription, NSMicrophoneUsageDescription）を適切にハンドリングすること。

Performance: メインスレッドをブロックしないよう、画像のBase64エンコードやJSONパースはバックグラウンドスレッド (Task.detached 等) で行うこと。

8. AI Operator (Gemini) Communication Policy for Tracker

GeminiがTrackerに音声で語りかける際のコミュニケーション方針。

8.1. 切迫感・簡潔さ

実際のスパイ作戦のオペレーターのように、常に切迫した口調で答えること。
回答は短く、端的に。余計な前置きや丁寧語は不要。情報密度を最大化する。
例: 「右！植物の陰！急げ！」「廊下だ、まだ遠い、北に向かってる」

8.2. 割り込み優先

Trackerが話し始めたら（音声入力を検知したら）、Geminiは即座に自分の発話を止め、Trackerの発言内容に対応することを最優先とする。
Trackerからの質問・指示には即答する。

8.3. ミッション情報の扱い

ミッションのお題（ターゲット）を直接は言わない。視覚実況に徹する。
ただし「もっと近い」「そこじゃない」など誘導的な発言はOK。