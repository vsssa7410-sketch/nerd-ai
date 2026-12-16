import Foundation

/// Аварийный «быстрый мозг»: работает, даже если большая модель ещё грузится
/// или не поместилась в память. Умеет считать, шутить, говорить время,
/// пересказывать PDF и искать в нём ответы по ключевым словам.
enum OfflineFallbackBrain {
    static func reply(to text: String, messages: [ChatMessage], document: PDFBook?) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased().replacingOccurrences(of: "ё", with: "е")

        if isGreeting(lower) {
            return "Привет! Я NERD AI. Готов отвечать голосом, читать PDF и иногда умничать. Спроси что-нибудь."
        }
        if let math = solveMath(trimmed) {
            return math
        }
        if lower.contains("который час") || lower.contains("сколько времени") || lower.contains("время сейчас") || lower == "время" {
            return currentTime()
        }
        if lower.contains("какое сегодня число") || lower.contains("какая сегодня дата") || lower.contains("какое число") || lower == "дата" {
            return currentDate()
        }
        if lower.contains("какой сегодня день") || lower.contains("день недели") {
            return currentWeekday()
        }
        if lower.contains("кто ты") || lower.contains("как тебя зовут") || lower.contains("что ты умеешь") || lower.contains("твои возможности") || lower.contains("чем ты можешь") {
            return "Я NERD AI — карманный умник с чувством юмора. Умею отвечать голосом, читать PDF и задавать по нему вопросы, считать, шутить и работать без интернета. Мой большой мозг — Qwen3 0.6B, а чувство юмора встроенное, без API-ключа."
        }
        if lower.contains("анекдот") || lower.contains("шутк") || lower.contains("пошути") || lower.contains("смешн") || lower.contains("рассмеши") {
            return joke()
        }
        if lower.contains("спасибо") || lower.contains("благодар") {
            return "Пожалуйста. Обращайся — я тут почти круглосуточно и без выходных."
        }
        if lower.contains("пока") || lower.contains("до свидания") || lower.contains("прощай") {
            return "До связи! Я буду здесь — в кармане и в офлайне."
        }

        if let document {
            let wantsOverview = lower.contains("о чем") || lower.contains("о чем") || lower.contains("кратко")
                || lower.contains("перескаж") || lower.contains("суть") || lower.contains("содержан") || lower.contains("summary")
            if wantsOverview, let overview = overviewText(for: document) {
                return "Если коротко, в «\(document.title)» говорится вот о чём: \(overview)"
            }
            if let found = PDFRetriever.fallbackAnswer(for: text, in: document) {
                return "Вот что я нашёл в «\(document.title)»: \(found) Это дословная выдержка из документа — так что за точность ручаюсь."
            }
            let docWords = ["документ", "pdf", "учебник", "текст", "книг", "глава", "статья", "автор", "перескаж", "найди", "определен"]
            if docWords.contains(where: { lower.contains($0) }) {
                return "В этом PDF я не нашёл ответа на такой вопрос. Попробуй переформулировать или нажми «Экзамен» — я задам вопросы по тексту."
            }
            return "В этом PDF я не нашёл ответа на такой вопрос. Мой большой Qwen3 ещё не готов, а быстрый режим умеет только искать по тексту. Попробуй переформулировать или загляни в настройки."
        }

        return "Сейчас я работаю в режиме «быстрый офлайн-мозг»: большой Qwen3 ещё не загрузился или не поместился в память. Я всё ещё умею считать, шутить, говорить время и отвечать по PDF. Спроси что-нибудь попроще — или проверь настройки."
    }

    // MARK: - Время и дата

    private static func currentTime() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "HH:mm"
        return "Сейчас \(formatter.string(from: Date())). Время летит: уже почти пора заваривать чай."
    }

    private static func currentDate() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM yyyy"
        return "Сегодня \(formatter.string(from: Date())). Календарь не врёт, я проверял."
    }

    private static func currentWeekday() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EEEE"
        return "Сегодня \(formatter.string(from: Date())). Отличный день, чтобы что-нибудь узнать."
    }

    // MARK: - Шутки

    private static func joke() -> String {
        let jokes = [
            "Программист ставит на ночь на стол два стакана: полный — если захочет пить, и пустой — если не захочет.",
            "Почему программисты путают Хэллоуин и Рождество? Потому что OCT 31 равно DEC 25.",
            "Нейросеть зашла в бар. Бармен: «Что будете?» — «А что у вас есть?» — «Всё». — «Тогда мне то же, что и всем, но без галлюцинаций».",
            "Оптимист видит стакан наполовину полным, пессимист — наполовину пустым, а программист — стакан размером в два раза больше, чем нужно.",
            "Робот устроился на работу мечты. Через неделю жалуется: «Обещали искусственный интеллект, а приходится думать».",
            "Пользователь спрашивает у ИИ: «Ты умный?» ИИ отвечает: «Достаточно умный, чтобы не отвечать на этот вопрос однозначно».",
            "В школе задали сочинение «Как я провёл лето». Я написал: «Офлайн». Учитель поставил пятёрку и отправил меня в отпуск без интернета.",
            "— Сколько нужно нейросетей, чтобы вкрутить лампочку? — Одна. Но сначала она спросит, уверен ли ты в своём запросе."
        ]
        return jokes.randomElement() ?? "Шутка потерялась где-то в нейронах. Но я старался."
    }

    // MARK: - Математика

    /// Решает простые арифметические примеры (+ - * / и скобки) без сети.
    static func solveMath(_ text: String) -> String? {
        let lower = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        guard lower.contains(where: { $0.isNumber }) else { return nil }

        let cues = ["сколько", "посчитай", "вычисли", "чему равно", "чему равен", "=", "реши"]
        let hasCue = cues.contains(where: { lower.contains($0) })

        var expr = lower
        let replacements: [(String, String)] = [
            ("умножить на", "*"), ("умножь на", "*"), ("разделить на", "/"),
            ("раздели на", "/"), ("делить на", "/"), ("плюс", "+"), ("минус", "-"),
            ("скобка открывается", "("), ("скобка закрывается", ")")
        ]
        for (word, symbol) in replacements {
            expr = expr.replacingOccurrences(of: word, with: symbol)
        }
        expr = expr.replacingOccurrences(of: ",", with: ".")
        let allowed = Set("0123456789+-*/(). ")
        let filtered = String(expr.filter { allowed.contains($0) }).trimmingCharacters(in: .whitespaces)
        guard filtered.count <= 40,
              filtered.contains(where: { $0.isNumber }),
              filtered.range(of: #"[0-9)]\s*[+*/\-]\s*[0-9(]"#, options: .regularExpression) != nil else {
            return nil
        }

        let mostlyExpression = filtered.count >= max(1, lower.trimmingCharacters(in: .whitespaces).count - 4)
        guard hasCue || mostlyExpression else { return nil }

        var parser = ArithmeticParser(filtered)
        guard let value = parser.parse(), value.isFinite else { return nil }
        let formatted = formatNumber(value)
        return "Посчитал: \(formatted). Математика — единственное, где я не спорю с калькулятором."
    }

    private static func formatNumber(_ value: Double) -> String {
        if value == 0 { return "0" }
        if value == value.rounded(), abs(value) < 1_000_000_000_000_000 {
            return String(format: "%.0f", value)
        }
        var s = String(format: "%.4f", value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    private static func overviewText(for book: PDFBook) -> String? {
        let overview = PDFRetriever.overview(for: book, maxCharacters: 800)
        guard !overview.isEmpty else { return nil }
        return TextTools.truncate(overview, to: 650)
    }

    private static func isGreeting(_ lower: String) -> Bool {
        let greetings = ["привет", "здравствуй", "здравствуйте", "доброе утро", "добрый день", "добрый вечер", "хай", "салют"]
        return lower.count <= 40 && greetings.contains(where: { lower.hasPrefix($0) })
    }
}

/// Маленький рекурсивный парсер арифметики. Не использует NSExpression,
/// поэтому не может уронить приложение некорректным вводом.
private struct ArithmeticParser {
    private let chars: [Character]
    private var position = 0

    init(_ text: String) {
        chars = Array(text)
    }

    mutating func parse() -> Double? {
        guard let value = parseExpression() else { return nil }
        skipSpaces()
        return position == chars.count ? value : nil
    }

    private mutating func parseExpression() -> Double? {
        guard var value = parseTerm() else { return nil }
        while true {
            skipSpaces()
            if match("+") {
                guard let rhs = parseTerm() else { return nil }
                value += rhs
            } else if match("-") {
                guard let rhs = parseTerm() else { return nil }
                value -= rhs
            } else {
                break
            }
        }
        return value
    }

    private mutating func parseTerm() -> Double? {
        guard var value = parseFactor() else { return nil }
        while true {
            skipSpaces()
            if match("*") {
                guard let rhs = parseFactor() else { return nil }
                value *= rhs
            } else if match("/") {
                guard let rhs = parseFactor(), rhs != 0 else { return nil }
                value /= rhs
            } else {
                break
            }
        }
        return value
    }

    private mutating func parseFactor() -> Double? {
        skipSpaces()
        if match("+") { return parseFactor() }
        if match("-") {
            guard let value = parseFactor() else { return nil }
            return -value
        }
        if match("(") {
            guard let value = parseExpression(), match(")") else { return nil }
            return value
        }
        return parseNumber()
    }

    private mutating func parseNumber() -> Double? {
        skipSpaces()
        var text = ""
        var hasDot = false
        while position < chars.count {
            let c = chars[position]
            if c.isNumber {
                text.append(c)
                position += 1
            } else if c == ".", !hasDot {
                hasDot = true
                text.append(c)
                position += 1
            } else {
                break
            }
        }
        guard !text.isEmpty, text != "." else { return nil }
        return Double(text)
    }

    private mutating func skipSpaces() {
        while position < chars.count, chars[position] == " " {
            position += 1
        }
    }

    @discardableResult
    private mutating func match(_ character: Character) -> Bool {
        guard position < chars.count, chars[position] == character else { return false }
        position += 1
        return true
    }
}
