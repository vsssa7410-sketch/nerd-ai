import Foundation

enum SpeechSanitizer {
    /// Готовит текст ответа к озвучке: убирает Markdown, эмодзи, ссылки и
    /// сокращения, которые русский голос читает некрасиво.
    static func cleanForSpeech(_ text: String, maxLength: Int = 2400) -> String {
        var s = text
        s = s.replacingOccurrences(of: "_+", with: " пропуск ", options: .regularExpression)
        s = s.replacingOccurrences(of: "```[\\s\\S]*?```", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: "[*`#>|~]", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?m)^\\s*[-–—•]\\s*", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\bPDF\\b", with: "пэ-дэ-эф", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "NERD AI", with: "НЕРД АЙ", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "т.д.", with: "так далее", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "т.е.", with: "то есть", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "стр.", with: "страница", options: .caseInsensitive)
        s = String(String.UnicodeScalarView(s.unicodeScalars.filter { !isEmoji($0) }))
        s = s.replacingOccurrences(of: "\\s*\\n+\\s*", with: ". ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\.{2,}", with: ".", options: .regularExpression)
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count > maxLength {
            let cut = String(s.prefix(maxLength))
            if let lastDot = cut.lastIndex(of: ".") {
                s = String(cut[...lastDot])
            } else {
                s = cut + "…"
            }
        }
        return s
    }

    private static func isEmoji(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x1F000...0x1FAFF).contains(v)
            || (0x2600...0x27BF).contains(v)
            || (0x1F1E6...0x1F1FF).contains(v)
            || v == 0xFE0F
            || v == 0x200D
            || v == 0x20E3
    }
}
