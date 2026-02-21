import SwiftUI

struct ReadyView: View {
    @EnvironmentObject var gameManager: GameManager
    @State private var countdown = 3
    @State private var scale: CGFloat = 0.5
    @State private var opacity: Double = 1.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                Text(gameManager.language == .japanese ? "準備完了" : "GET READY")
                    .font(.system(size: 20, weight: .black, design: .default))
                    .foregroundColor(Color(hex: "00ff41").opacity(0.7))
                    .tracking(6)

                Text("\(countdown)")
                    .font(.system(size: 140, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
                    .scaleEffect(scale)
                    .opacity(opacity)

                Text(gameManager.language == .japanese ? "Runner: 画面を持ち、走って逃げろ\nTracker: イヤホンを付け、目を閉じろ" : "Runner: Take the screen and run\nTracker: Put on earphones and close eyes")
                    .font(.system(size: 14, weight: .medium, design: .default))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
            }
        }
        .onAppear { animateTick() }
    }

    private func animateTick() {
        scale = 0.5; opacity = 1.0
        withAnimation(.spring(response: 0.3)) { scale = 1.0 }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            withAnimation(.easeIn(duration: 0.3)) { opacity = 0 }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if countdown > 1 {
                countdown -= 1
                animateTick()
            }
        }
    }
}
