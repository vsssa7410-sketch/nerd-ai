import Foundation

struct TextChunk {
    let page: Int
    let text: String
    let termStems: Set<String>
}

enum PDFRetriever {
    static func chunks(for book: PDFBook) -> [TextChunk] {
        var result: [TextChunk] = []
        for (index, page) in book.pages.enumerated() {
            let cleanPage = TextTools.tidy(page)
            guard !cleanPage.isEmpty else { continue }
            var current = ""
            for sentence in TextTools.sentences(in: cleanPage) {
                if current.count + sentence.count > 700, !current.isEmpty {
                    result.append(TextChunk(page: index + 1, text: current, termStems: TextTools.stems(in: current)))
                    current = ""
                }
                current += current.isEmpty ? sentence : " " + sentence
            }
            if !current.isEmpty {
                result.append(TextChunk(page: index + 1, text: current, termStems: TextTools.stems(in: current)))
            }
        }
        return result
    }

    /// Возвращает наиболее релевантные фрагменты с номерами страниц.
    /// Если совпадений почти нет (например, вопрос «о чём документ»),
    /// берёт фрагменты, равномерно распределённые по всему документу.
    static func relevantContext(for query: String, in book: PDFBook, maxCharacters: Int) -> String {
        let allChunks = chunks(for: book)
        guard !allChunks.isEmpty, maxCharacters > 80 else { return "" }
        let queryStems = TextTools.stems(in: query)
        var scored: [(chunk: TextChunk, score: Double)] = allChunks.map { chunk in
            let overlap = queryStems.intersection(chunk.termStems).count
            let score = Double(overlap) / sqrt(Double(max(chunk.termStems.count, 1))) + Double(overlap) * 0.2
            return (chunk, score)
        }
        scored.sort { $0.score > $1.score }
        let strong = scored.filter { $0.score > 0.08 }

        let picked: [TextChunk]
        if strong.isEmpty {
            picked = spanning(allChunks, maxCharacters: maxCharacters)
        } else {
            var chosen: [TextChunk] = []
            var used = 0
            for item in strong {
                let addition = item.chunk.text.count + 20
                if used + addition > maxCharacters, !chosen.isEmpty { break }
                chosen.append(item.chunk)
                used += addition
                if used >= maxCharacters { break }
            }
            picked = chosen.isEmpty ? spanning(allChunks, maxCharacters: maxCharacters) : chosen
        }

        var result = ""
        for chunk in picked {
            let piece = "[стр. \(chunk.page)] \(chunk.text)\n"
            if result.count + piece.count > maxCharacters + 240 { break }
            result += piece
        }
        return TextTools.truncate(result, to: maxCharacters)
    }

    static func overview(for book: PDFBook, maxCharacters: Int = 800) -> String {
        let allChunks = chunks(for: book)
        guard !allChunks.isEmpty else { return "" }
        return spanning(allChunks, maxCharacters: maxCharacters)
            .map(\.text)
            .joined(separator: " ")
    }

    /// Ответ «своими словами документа» без языковой модели: лучшие предложения
    /// по совпадению ключевых слов. Нужен как аварийный офлайн-режим.
    static func fallbackAnswer(for query: String, in book: PDFBook, maxCharacters: Int = 650) -> String? {
        let queryStems = TextTools.stems(in: query)
        guard !queryStems.isEmpty else { return nil }

        var best: [(sentence: String, page: Int, score: Double)] = []
        for (index, page) in book.pages.enumerated() {
            for sentence in TextTools.sentences(in: page) where sentence.count >= 25 {
                let stems = TextTools.stems(in: sentence)
                let overlap = queryStems.intersection(stems).count
                guard overlap > 0 else { continue }
                let score = Double(overlap) / sqrt(Double(max(stems.count, 1)))
                best.append((sentence, index + 1, score))
            }
        }
        best.sort { $0.score > $1.score }
        guard let top = best.first, top.score > 0.05 else { return nil }

        var result = ""
        for item in best.prefix(3) where item.score >= top.score * 0.55 {
            let piece = (result.isEmpty ? "" : " ") + item.sentence
            if result.count + piece.count > maxCharacters { break }
            result += piece
        }
        return result.isEmpty ? nil : result
    }

    private static func spanning(_ chunks: [TextChunk], maxCharacters: Int) -> [TextChunk] {
        guard chunks.count > 1 else { return chunks }
        let count = max(1, min(chunks.count, max(1, maxCharacters / 450)))
        guard count < chunks.count else { return chunks }
        var picked: [TextChunk] = []
        for i in 0..<count {
            let index = Int(Double(i) * Double(chunks.count - 1) / Double(max(count - 1, 1)))
            picked.append(chunks[index])
        }
        return picked
    }
}
