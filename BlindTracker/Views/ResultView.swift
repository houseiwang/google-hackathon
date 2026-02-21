import SwiftUI

struct ResultView: View {
    @EnvironmentObject var gameManager: GameManager
    let winner: Winner

    @State private var textScale: CGFloat = 0.3
    @State private var particles = false

    var isTrackerWin: Bool { winner == .tracker }

    var body: some View {
        ZStack {
            // Background
            LinearGradient(
                colors: isTrackerWin
                    ? [Color(hex: "1a0000"), Color(hex: "3a0000")]
                    : [Color(hex: "0a0a0a"), Color(hex: "0d1f0d")],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 40) {
                Spacer()

                // Icon
                Image(systemName: isTrackerWin ? "figure.stand" : "figure.run")
                    .font(.system(size: 80, weight: .thin))
                    .foregroundColor(isTrackerWin ? Color(hex: "ff3b30") : Color(hex: "00ff41"))
                    .shadow(color: (isTrackerWin ? Color(hex: "ff3b30") : Color(hex: "00ff41")).opacity(0.6),
                            radius: 24)

                VStack(spacing: 12) {
                    let trackerWinText = gameManager.language == .japanese ? "TRACKERの勝利" : "TRACKER WINS"
                    let runnerWinText = gameManager.language == .japanese ? "RUNNERの逃げ切り" : "RUNNER ESCAPES"
                    Text(isTrackerWin ? trackerWinText : runnerWinText)
                        .font(.system(size: 32, weight: .black, design: .default))
                        .foregroundColor(.white)
                        .tracking(4)
                        .scaleEffect(textScale)

                    let trackerSubText = gameManager.language == .japanese ? "ターゲット確保完了" : "TARGET SECURED"
                    let runnerSubText = gameManager.language == .japanese ? "時間切れ：逃走成功" : "TIME UP: ESCAPED"
                    Text(isTrackerWin ? trackerSubText : runnerSubText)
                        .font(.system(size: 16, weight: .medium, design: .default))
                        .foregroundColor(.white.opacity(0.6))
                }

                Spacer()

                // Replay
                Button {
                    gameManager.resetToTitle()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.counterclockwise")
                        Text(gameManager.language == .japanese ? "もう一度プレイ" : "PLAY AGAIN")
                            .tracking(3)
                    }
                    .font(.system(size: 16, weight: .black, design: .default))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(isTrackerWin ? Color(hex: "ff3b30") : Color(hex: "00ff41"))
                    .cornerRadius(8)
                }
                .padding(.horizontal, 40)

                Spacer().frame(height: 40)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.2)) {
                textScale = 1.0
            }
        }
    }
}
