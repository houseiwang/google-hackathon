import Foundation

enum Winner {
    case tracker
    case runner
}

enum GameLanguage: String, CaseIterable, Identifiable {
    case japanese = "日本語"
    case english = "English"
    var id: String { self.rawValue }
}

enum GameState: Equatable {
    case title
    case ready
    case playing
    case result(winner: Winner)

    static func == (lhs: GameState, rhs: GameState) -> Bool {
        switch (lhs, rhs) {
        case (.title, .title), (.ready, .ready), (.playing, .playing):
            return true
        case (.result(let a), .result(let b)):
            switch (a, b) {
            case (.tracker, .tracker), (.runner, .runner): return true
            default: return false
            }
        default:
            return false
        }
    }
}
