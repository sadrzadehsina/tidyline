import NaturalLanguage

enum MessageAction: String, CaseIterable, Sendable {
    case polish = "Polish original"
    case french = "French → English"
    case italian = "Italian → English"
    case english = "Translate to English"

    var source: String? {
        switch self {
        case .polish, .english: nil
        case .french: "French"
        case .italian: "Italian"
        }
    }

    static func detect(_ message: String) -> Self {
        // Limit recognition work while typing. The complete message still goes to Codex.
        let sample = String(message.prefix(2048))
        let words = sample.lowercased().split { !$0.isLetter }
        guard !words.isEmpty else { return .polish }

        // Short greetings are often classified as a different Romance language.
        if words.count <= 4 {
            switch words[0] {
            case "bonjour", "bonsoir", "salut", "coucou", "merci": return .french
            case "ciao", "grazie", "buongiorno", "buonasera", "arrivederci": return .italian
            default: break
            }
            if words == ["ok", "merci"] || words == ["je", "t", "aime"] { return .french }
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        let scores = recognizer.languageHypotheses(withMaximum: 3)
        // Keep Polish for ambiguous fragments and unsupported languages.
        if scores[.french, default: 0] > 0.5 { return .french }
        if scores[.italian, default: 0] > 0.5 { return .italian }
        return .polish
    }
}
