import Foundation

enum QuizEngine {
    private static let badWords: Set<String> = [
        "который", "которая", "которое", "которые", "которых", "котором", "которую", "которого",
        "поэтому", "потому", "например", "является", "являются", "называется", "называют", "состоит",
        "состоят", "может", "могут", "должен", "должна", "должно", "должны", "происходит", "происходят",
        "используется", "используются", "применяется", "применяются", "имеет", "имеют", "входит", "входят",
        "которые", "только", "также", "тоже", "очень", "более", "менее", "между", "через", "после", "перед",
        "позволяет", "позволяют", "можно", "нужно", "надо", "будет", "будут", "бывает", "бывают", "данный",
        "данная", "данное", "данные", "данном", "данных", "другой", "другая", "другое", "другие", "других",
        "каждый", "каждая", "каждое", "каждые", "необходимо", "различных", "различные", "несколько"
    ]

    static func candidates(in book: PDFBook) -> [QuizQuestion] {
        var result: [QuizQuestion] = []
        var seen = Set<String>()

        for (pageIndex, pageText) in book.pages.enumerated() {
            for rawSentence in TextTools.sentences(in: pageText) {
                let sentence = TextTools.tidy(rawSentence)
                guard sentence.count >= 70, sentence.count <= 300 else { continue }
                guard !sentence.contains("http"), !sentence.contains("@") else { continue }
                guard let term = pickTerm(in: sentence) else { continue }
                guard let range = sentence.range(of: term, options: [.caseInsensitive]) else { continue }
                let blanked = sentence.replacingCharacters(in: range, with: "_____")
                guard blanked.contains("_____") else { continue }
                let prompt = "Закончи фразу из документа (стр. \(pageIndex + 1)): «\(blanked)»"
                let key = TextTools.normalized(prompt) + "|" + TextTools.normalized(term)
                guard seen.insert(key).inserted else { continue }
                let hint = "\(term.count) букв, начало: «\(term.prefix(3))…»"
                result.append(
                    QuizQuestion(
                        key: key,
                        prompt: prompt,
                        answer: term,
                        page: pageIndex + 1,
                        hint: hint,
                        excerpt: sentence
                    )
                )
            }
        }
        return result
    }

    static func makeQuestion(from book: PDFBook, askedKeys: Set<String>) -> QuizQuestion? {
        candidates(in: book)
            .filter { !askedKeys.contains($0.key) }
            .randomElement()
    }

    static func check(answer: String, for question: QuizQuestion) -> Bool {
        let expected = TextTools.normalized(question.answer)
        let got = TextTools.normalized(answer)
        guard !expected.isEmpty, !got.isEmpty else { return false }
        if got.contains(expected) || expected.contains(got) {
            if got.count >= 4 { return true }
        }
        let expectedStem = TextTools.stem(expected)
        let expectedPrefix = String(expected.prefix(5))
        for word in got.split(separator: " ").map(String.init) where word.count >= 4 {
            let stem = TextTools.stem(word)
            if stem == expectedStem { return true }
            let prefix = String(word.prefix(5))
            if word.count >= 5, expected.hasPrefix(prefix) { return true }
            if expected.count >= 5, word.hasPrefix(expectedPrefix) { return true }
        }
        return false
    }

    static func praise() -> String {
        [
            "В точку! Даже придраться не к чему.",
            "Верно! Ты явно читал этот PDF, а не просто листал картинки.",
            "Точно! Красиво, как хорошая формула.",
            "Есть контакт! Ответ правильный."
        ].randomElement() ?? "Верно!"
    }

    static func consolation() -> String {
        [
            "Ничего, ошибка — это тоже обратная связь, просто с горчинкой.",
            "Не страшно: сейчас запомнишь лучше, чем после трёх перечитываний.",
            "Бывает. Зато следующий вопрос будет шансом на реванш.",
            "Почти! Точнее — не почти, но за попытку пятёрка с плюсом за смелость."
        ].randomElement() ?? "Не страшно."
    }

    private static func pickTerm(in sentence: String) -> String? {
        // 1) «Термин — это ...»
        if let term = firstCapture(
            pattern: #"([А-ЯЁA-Z][а-яёa-z\-]{4,})\s+—\s+это"#,
            in: sentence
        ), isGoodTerm(term) {
            return term
        }
        // 2) «... называется термином»
        if let term = firstCapture(
            pattern: #"называется\s+([а-яёa-z\-]{5,})"#,
            in: sentence
        ), isGoodTerm(term) {
            return term
        }
        // 3) Самое длинное подходящее слово в предложении
        let words = sentence.components(separatedBy: CharacterSet.letters.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 6 && $0.count <= 20 }
            .filter { !badWords.contains($0.lowercased()) && !TextTools.stopwords.contains($0.lowercased()) }
        return words.max(by: { $0.count < $1.count })
    }

    private static func isGoodTerm(_ term: String) -> Bool {
        guard term.count >= 5, term.count <= 24 else { return false }
        let lower = term.lowercased()
        return !badWords.contains(lower) && !TextTools.stopwords.contains(lower)
    }

    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range), match.numberOfRanges > 1 else { return nil }
        let captured = ns.substring(with: match.range(at: 1))
        return captured.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
