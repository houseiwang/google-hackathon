import SwiftUI

struct ContentView: View {
    @EnvironmentObject var gameManager: GameManager

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch gameManager.currentState {
            case .title:
                TitleView()
                    .transition(.opacity)
            case .ready:
                ReadyView()
                    .transition(.opacity)
            case .playing:
                PlayingView()
                    .transition(.opacity)
            case .result(let winner):
                ResultView(winner: winner)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: gameManager.currentState)
    }
}
