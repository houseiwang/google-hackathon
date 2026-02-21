import SwiftUI

struct TitleView: View {
    @EnvironmentObject var gameManager: GameManager
    @State private var apiKey: String = ""
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Background
            LinearGradient(colors: [Color(hex: "0a0a0a"), Color(hex: "0d1f0d")],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 48) {
                    Spacer().frame(height: 60) // Add some top padding instead of Spacer() since we are in a ScrollView now

                    // Language Selector
                    Picker("Language", selection: $gameManager.language) {
                        ForEach(GameLanguage.allCases) { lang in
                            Text(lang.rawValue).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 32)
                    .colorScheme(.dark)

                    // Title
                    VStack(spacing: 8) {
                        Text("THE BLIND")
                            .font(.system(size: 42, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .tracking(8)
                        Text("TRACKER")
                            .font(.system(size: 54, weight: .black, design: .monospaced))
                            .foregroundColor(Color(hex: "00ff41"))
                            .tracking(10)
                            .shadow(color: Color(hex: "00ff41").opacity(0.8), radius: pulse ? 20 : 8)
                            .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
                    }

                    // Subtitle
                    Text(gameManager.language == .japanese ? "見つけろ。追え。捕まえろ。" : "FIND. TRACK. CATCH.")
                        .font(.system(size: 13, weight: .semibold, design: .default))
                        .foregroundColor(Color(hex: "00ff41").opacity(0.6))
                        .tracking(4)

                    Spacer().frame(height: 40) // Spacing before input

                    // API Key Input
                    VStack(alignment: .leading, spacing: 8) {
                        Text(gameManager.language == .japanese ? "GEMINI API キー" : "GEMINI API KEY")
                            .font(.system(size: 11, weight: .bold, design: .default))
                            .foregroundColor(Color(hex: "00ff41").opacity(0.7))
                            .tracking(3)

                        SecureField(gameManager.language == .japanese ? "APIキーを入力" : "Enter API Key", text: $apiKey)
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color(hex: "00ff41").opacity(0.4), lineWidth: 1)
                            )
                            .cornerRadius(8)
                    }
                    .padding(.horizontal, 32)


                    // Start Button
                    Button(action: {
                        guard !apiKey.isEmpty else { return }
                        gameManager.startGame(apiKey: apiKey)
                    }) {
                        HStack(spacing: 12) {
                            Image(systemName: "play.fill")
                            Text(gameManager.language == .japanese ? "ミッション開始" : "START MISSION")
                                .tracking(3)
                        }
                        .font(.system(size: 16, weight: .black, design: .default))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            apiKey.isEmpty
                                ? Color(hex: "00ff41").opacity(0.3)
                                : Color(hex: "00ff41")
                        )
                        .cornerRadius(8)
                    }
                    .disabled(apiKey.isEmpty)
                    .padding(.horizontal, 32)
                    
                    Spacer().frame(height: 60)
                }
            }
        }
        .onAppear { pulse = true }
    }
}

// MARK: - Color hex helper
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6:  (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(.sRGB, red: Double(r)/255, green: Double(g)/255, blue: Double(b)/255, opacity: Double(a)/255)
    }
}
