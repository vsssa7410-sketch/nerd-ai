import Foundation

/// Текст PDF, уже извлечённый на устройстве. Страницы хранятся отдельно,
/// чтобы можно было показывать номер страницы в ответах и вопросах экзамена.
struct PDFBook: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var fileName: String
    var pages: [String]
    var addedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        fileName: String,
        pages: [String],
        addedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.pages = pages
        self.addedAt = addedAt
    }

    var pageCount: Int { pages.count }
    var characterCount: Int { pages.reduce(0) { $0 + $1.count } }
}

struct QuizQuestion: Identifiable, Equatable {
    let id: UUID
    let key: String
    let prompt: String
    let answer: String
    let page: Int
    let hint: String
    let excerpt: String

    init(id: UUID = UUID(), key: String, prompt: String, answer: String, page: Int, hint: String, excerpt: String) {
        self.id = id
        self.key = key
        self.prompt = prompt
        self.answer = answer
        self.page = page
        self.hint = hint
        self.excerpt = excerpt
    }
}
