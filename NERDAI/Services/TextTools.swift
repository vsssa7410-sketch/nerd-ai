import Foundation

enum TextTools {
    static let stopwords: Set<String> = [
        "это", "этот", "эта", "эти", "этого", "этому", "этим", "этом", "этой", "этих",
        "как", "какой", "какая", "какое", "какие", "каких", "каком", "какую", "какому",
        "что", "чтобы", "чем", "чего", "чему", "кто", "кого", "кому", "кем",
        "где", "куда", "откуда", "когда", "почему", "зачем", "сколько", "такой", "такая", "такое", "такие",
        "для", "при", "про", "через", "между", "после", "перед", "над", "под", "без", "более", "менее",
        "или", "или", "либо", "если", "потому", "поэтому", "также", "тоже", "только", "уже", "ещё", "еще",
        "очень", "так", "там", "тут", "здесь", "вот", "был", "была", "было", "были", "быть", "будет", "будут",
        "есть", "нет", "может", "могут", "можно", "нужно", "надо", "должен", "должна", "должно", "должны",
        "который", "которая", "которое", "которые", "которых", "котором", "которую", "которого",
        "его", "её", "ее", "их", "они", "она", "оно", "он", "мы", "вы", "ты", "я",
        "все", "всё", "всех", "всем", "всеми", "сам", "сама", "само", "сами", "свой", "своя", "своё", "свое",
        "один", "одна", "одно", "одни", "два", "две", "три", "четыре", "пять",
        "является", "являются", "называется", "называют", "например", "данный", "данная", "данное", "данные",
        "данном", "данных", "случае", "случая", "числе", "числа", "том", "этом", "него", "нее", "неё",
        "также", "тогда", "теперь", "сейчас", "бывает", "бывают", "происходит", "происходят", "имеет", "имеют",
        "используется", "используются", "применяется", "применяются", "состоит", "состоят", "входит", "входят"
    ]

    /// Нижний регистр, ё → е, только буквы/цифры, одиночные пробелы.
    static func normalized(_ text: String) -> String {
        let lower = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        let cleaned = lower.map { character -> Character in
            let isLetterOrDigit = character.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
            return isLetterOrDigit ? character : " "
        }
        return String(cleaned).split(separator: " ").joined(separator: " ")
    }

    /// Очень лёгкий стеммер: срезает наиболее частые русские окончания.
    /// Он не претендует на лингвистическую точность — нужен только для поиска по PDF.
    static func stem(_ word: String) -> String {
        let w = word.lowercased().replacingOccurrences(of: "ё", with: "е")
        guard w.count > 4 else { return w }
        let endings = [
            "иями", "ями", "ами", "ого", "ему", "ыми", "ими", "ение", "ения", "ений", "ению",
            "ать", "ить", "еть", "ться", "ется", "ются", "ается", "яются", "ость", "ости",
            "ому", "его", "ых", "их", "ый", "ий", "ая", "яя", "ое", "ее", "ые", "ие",
            "ую", "юю", "ов", "ев", "ей", "ой", "ом", "ем", "ам", "ям", "ах", "ях",
            "а", "я", "ы", "и", "у", "ю", "е", "о", "ь"
        ]
        for ending in endings where w.count > ending.count + 2 && w.hasSuffix(ending) {
            return String(w.dropLast(ending.count))
        }
        return w
    }

    static func tokens(in text: String) -> [String] {
        normalized(text)
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count >= 3 && !stopwords.contains($0) }
    }

    static func stems(in text: String) -> Set<String> {
        Set(tokens(in: text).map(stem).filter { $0.count >= 3 })
    }

    static func tidy(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func truncate(_ text: String, to limit: Int) -> String {
        guard limit > 0, text.count > limit else { return text }
        let cut = String(text.prefix(limit))
        if let dot = cut.lastIndex(of: "."), cut.distance(from: cut.startIndex, to: dot) > limit / 2 {
            return String(cut[...dot])
        }
        if let space = cut.lastIndex(of: " ") {
            return String(cut[..<space]).trimmingCharacters(in: .whitespaces) + "…"
        }
        return cut + "…"
    }

    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [.bySentences, .substringNotRequired]) { _, range, _, _ in
            let sentence = tidy(String(text[range]))
            if sentence.count > 1 {
                result.append(sentence)
            }
        }
        if result.isEmpty {
            result = text.components(separatedBy: .newlines).map(tidy).filter { $0.count > 20 }
        }
        return result
    }
}
