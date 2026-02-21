import SwiftUI
import AVFoundation

// MARK: - Camera Preview
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

// MARK: - Playing View
struct PlayingView: View {
    @EnvironmentObject var gameManager: GameManager
    @State private var timerScale: CGFloat = 1.0
    @Namespace private var animationNamespace

    var timerColor: Color {
        if gameManager.timeRemaining > 30 { return Color(hex: "00ff41") }
        if gameManager.timeRemaining > 10 { return .yellow }
        return .red
    }

    var body: some View {
        ZStack {
            // Camera Preview
            CameraPreviewView(session: gameManager.cameraManager.session)
                .ignoresSafeArea()

            // Dark overlay
            Color.black.opacity(0.35).ignoresSafeArea()

            VStack(spacing: 0) {
                // ── TOP: Timer ──
                VStack(spacing: 4) {
                    Text(String(format: "%02d", gameManager.timeRemaining))
                        .font(.system(size: 80, weight: .black, design: .monospaced))
                        .foregroundColor(timerColor)
                        .shadow(color: timerColor.opacity(0.8), radius: 16)
                        .scaleEffect(timerScale)
                        .onChange(of: gameManager.timeRemaining) { _ in
                            withAnimation(.spring(response: 0.15)) { timerScale = 1.15 }
                            withAnimation(.spring(response: 0.3).delay(0.15)) { timerScale = 1.0 }
                        }

                    Text(gameManager.language == .japanese ? "残り秒数" : "TIME REMAINING")
                        .font(.system(size: 11, weight: .bold, design: .default))
                        .foregroundColor(.white.opacity(0.6))
                        .tracking(3)
                }
                .padding(.top, 60)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [.black.opacity(0.7), .clear],
                                   startPoint: .top, endPoint: .bottom)
                )

                Spacer()

                // ── CENTER: Mission Targets Checklist ──
                VStack(spacing: 12) {
                    let targetLabel = gameManager.language == .japanese ? "ターゲット" : "TARGETS"
                    Text("\(targetLabel)  \(gameManager.clearedCount)/\(gameManager.missionTargets.count)")
                        .font(.system(size: 11, weight: .black, design: .default))
                        .foregroundColor(Color(hex: "00ff41"))
                        .tracking(3)

                    ForEach(Array(gameManager.missionTargets.enumerated()), id: \.offset) { index, target in
                        let cleared = gameManager.missionCleared[index]
                        let isActive = index == gameManager.activeMissionIndex
                        let isPast = index < gameManager.activeMissionIndex
                        
                        HStack(spacing: 12) {
                            if isActive && !cleared {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.yellow)
                                    .matchedGeometryEffect(id: "activeIndicator", in: animationNamespace)
                            } else {
                                // Placeholder space to keep alignment
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14))
                                    .hidden()
                            }
                            
                            Image(systemName: cleared ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(cleared ? Color(hex: "00ff41") : (isActive ? .white : .white.opacity(0.3)))

                            Text(target)
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundColor(cleared ? Color(hex: "00ff41") : (isActive ? .white : .white.opacity(0.3)))
                                .strikethrough(cleared, color: Color(hex: "00ff41"))

                            Spacer()
                        }
                        .opacity(isPast && !cleared ? 0.3 : 1.0) // Fade out failed past missions further
                    }
                }
                .padding(.vertical, 20)
                .padding(.horizontal, 28)
                .background(.ultraThinMaterial)
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color(hex: "00ff41").opacity(0.5), lineWidth: 1)
                )
                .padding(.horizontal, 24)

                Spacer()

                // ── BOTTOM: CAUGHT button ──
                Button {
                    gameManager.trackerCaughtRunner()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 28, weight: .black))
                        Text(gameManager.language == .japanese ? "捕まえた！" : "CAUGHT!")
                            .font(.system(size: 20, weight: .black, design: .default))
                            .tracking(4)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 130)
                    .background(
                        LinearGradient(colors: [.clear, .black.opacity(0.6)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
}
