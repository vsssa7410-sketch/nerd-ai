import XCTest
@testable import NERDAI

final class TextToolsTests: XCTestCase {
    func testNormalization() {
        XCTAssertEqual(TextTools.normalized("Привет, МИР! Ёжик — 2026"), "привет мир ежик 2026")
    }

    func testStemming() {
        XCTAssertEqual(TextTools.stem("фотосинтеза"), "фотосинтез")
        XCTAssertEqual(TextTools.stem("растений"), "растен")
        XCTAssertEqual(TextTools.stem("кот"), "кот")
    }

    func testTruncate() {
        let text = "Первое предложение. Второе предложение очень длинное, чтобы не влезть целиком."
        let shortened = TextTools.truncate(text, to: 30)
        XCTAssertLessThanOrEqual(shortened.count, 31)
        XCTAssertTrue(shortened.hasSuffix("…") || shortened.hasSuffix("."))
    }

    func testSpeechSanitizer() {
        let cleaned = SpeechSanitizer.cleanForSpeech("**Привет!** Вот ответ 😀\n\nСтр. 5")
        XCTAssertFalse(cleaned.contains("*"))
        XCTAssertFalse(cleaned.contains("😀"))
        XCTAssertTrue(cleaned.contains("Привет"))
    }
}

final class PromptBuilderTests: XCTestCase {
    func testLocalPromptHasQwenNoThink() {
        let message = ChatMessage(role: .user, text: "Привет")
        let prompt = PromptBuilder.localPrompt(system: "Ты NERD AI", messages: [message])
        XCTAssertTrue(prompt.contains("<|im_start|>system\nТы NERD AI\n<|im_end|>"))
        XCTAssertTrue(prompt.contains("<|im_start|>user\nПривет\n<|im_end|>"))
        XCTAssertTrue(prompt.contains("<|im_start|>assistant\n<think>\n\n</think>"))
        XCTAssertTrue(prompt.hasSuffix("<|im_end|>\n") == false)
    }

    func testLocalOutputCleanup() {
        let raw = "NERD AI: <think>секрет</think>Вот ответ. <|im_end|>"
        XCTAssertEqual(LocalBrain.cleanOutput(raw), "Вот ответ.")
    }
}

final class PDFRetrieverTests: XCTestCase {
    private func sampleBook() -> PDFBook {
        PDFBook(
            title: "Биология",
            fileName: "bio.pdf",
            pages: [
                "Фотосинтез — это процесс образования органических веществ из углекислого газа и воды под действием света. Он происходит в хлоропластах растений и обеспечивает их энергией.",
                "Дыхание — это процесс окисления органических веществ с выделением энергии. Оно происходит в митохондриях клеток."
            ]
        )
    }

    func testRelevantContextFindsPhotosynthesis() {
        let context = PDFRetriever.relevantContext(for: "Что такое фотосинтез?", in: sampleBook(), maxCharacters: 500)
        XCTAssertTrue(context.contains("Фотосинтез"))
        XCTAssertTrue(context.contains("стр. 1"))
    }

    func testFallbackAnswer() {
        let answer = PDFRetriever.fallbackAnswer(for: "Где происходит дыхание?", in: sampleBook())
        XCTAssertNotNil(answer)
        XCTAssertTrue(answer!.lowercased().contains("митохондриях"))
    }

    func testOverviewIsNotEmpty() {
        XCTAssertFalse(PDFRetriever.overview(for: sampleBook()).isEmpty)
    }
}

final class QuizEngineTests: XCTestCase {
    private func sampleBook() -> PDFBook {
        PDFBook(
            title: "Биология",
            fileName: "bio.pdf",
            pages: [
                "Фотосинтез — это процесс образования органических веществ из углекислого газа и воды под действием света. Он происходит в хлоропластах растений и обеспечивает их энергией.",
                "Митохондрии — это органоиды клетки, в которых происходит окисление органических веществ и синтез молекул АТФ. Их иногда называют энергетическими станциями клетки."
            ]
        )
    }

    func testCandidatesGenerated() {
        let questions = QuizEngine.candidates(in: sampleBook())
        XCTAssertGreaterThanOrEqual(questions.count, 1)
        for question in questions {
            XCTAssertTrue(question.prompt.contains("_____"))
            XCTAssertGreaterThan(question.answer.count, 3)
        }
    }

    func testAnswerCheck() {
        let questions = QuizEngine.candidates(in: sampleBook())
        guard let question = questions.first else {
            return XCTFail("Нет вопросов")
        }
        XCTAssertTrue(QuizEngine.check(answer: question.answer, for: question))
        XCTAssertTrue(QuizEngine.check(answer: question.answer + "а", for: question))
        XCTAssertFalse(QuizEngine.check(answer: "совершенно другой ответ", for: question))
        XCTAssertFalse(QuizEngine.check(answer: "", for: question))
    }

    func testAskedQuestionsAreNotRepeated() {
        let book = sampleBook()
        let all = QuizEngine.candidates(in: book)
        let asked = Set(all.map(\.key))
        XCTAssertNil(QuizEngine.makeQuestion(from: book, askedKeys: asked))
    }
}

final class OfflineFallbackBrainTests: XCTestCase {
    func testSimpleMath() {
        XCTAssertTrue(OfflineFallbackBrain.solveMath("Сколько будет 2 + 2 * 2?")?.contains("6") == true)
        XCTAssertTrue(OfflineFallbackBrain.solveMath("Посчитай (10 - 4) / 3")?.contains("2") == true)
        XCTAssertTrue(OfflineFallbackBrain.solveMath("Вычисли 0.5 + 0.25")?.contains("0.75") == true)
    }

    func testNonMathIsNotHijacked() {
        XCTAssertNil(OfflineFallbackBrain.solveMath("Что такое COVID-19?"))
        XCTAssertNil(OfflineFallbackBrain.solveMath("Расскажи про 2 страны"))
    }

    func testJokeCommand() {
        let reply = OfflineFallbackBrain.reply(to: "Расскажи анекдот", messages: [], document: nil)
        XCTAssertGreaterThan(reply.count, 20)
    }
}

final class CloudBrainTests: XCTestCase {
    func testCleansPrefix() {
        XCTAssertEqual(CloudBrain.cleanOutput("  NERD AI: Привет!  "), "Привет!")
    }
}
