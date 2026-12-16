import Foundation
import PDFKit
import UIKit
import Vision

enum PDFLibraryError: LocalizedError {
    case unreadable
    case scannedTooLong
    case noText

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "Не удалось открыть этот файл как PDF."
        case .scannedTooLong:
            return "В PDF нет текстового слоя, а сканированных страниц больше 40. Распознавание такого объёма на телефоне займёт слишком много времени — попробуй PDF поменьше."
        case .noText:
            return "В этом PDF не удалось распознать текст. Возможно, это картинки без текста или защищённый документ."
        }
    }
}

enum PDFLibrary {
    static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("NERDAI", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static var booksFile: URL {
        appSupport.appendingPathComponent("books.json")
    }

    static var pdfDirectory: URL {
        let dir = appSupport.appendingPathComponent("PDFs", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func loadBooks() -> [PDFBook] {
        guard let data = try? Data(contentsOf: booksFile) else { return [] }
        return (try? JSONDecoder().decode([PDFBook].self, from: data)) ?? []
    }

    static func saveBooks(_ books: [PDFBook]) {
        guard let data = try? JSONEncoder().encode(books) else { return }
        try? data.write(to: booksFile, options: .atomic)
    }

    static func deleteFile(for book: PDFBook) {
        let url = pdfDirectory.appendingPathComponent("\(book.id.uuidString).pdf")
        try? FileManager.default.removeItem(at: url)
    }

    /// Читает PDF, при необходимости распознаёт сканы через Vision OCR.
    /// Вся работа идёт локально, в фоновом потоке.
    static func extractBook(from url: URL) async throws -> PDFBook {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        return try await Task.detached(priority: .userInitiated) { () -> PDFBook in
            guard let pdf = PDFDocument(url: url) else {
                throw PDFLibraryError.unreadable
            }
            let fallbackTitle = url.deletingPathExtension().lastPathComponent
            let metaTitle = (pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var title = metaTitle
            if title.isEmpty || title.lowercased().contains("untitled") || title.lowercased() == "document" || title.count > 90 {
                title = fallbackTitle
            }
            title = TextTools.tidy(title)
            if title.isEmpty { title = "Документ" }
            if title.count > 90 { title = String(title.prefix(90)) + "…" }

            var pages: [String] = []
            pages.reserveCapacity(pdf.pageCount)
            for index in 0..<pdf.pageCount {
                let text = (pdf.page(at: index)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                pages.append(text)
            }

            let rawTotal = pages.reduce(0) { $0 + $1.count }
            if rawTotal < 40 {
                guard pdf.pageCount <= 40 else { throw PDFLibraryError.scannedTooLong }
                pages = ocrPages(of: pdf)
            }

            let cleaned = pages.map { TextTools.tidy($0) }
            let total = cleaned.reduce(0) { $0 + $1.count }
            guard total >= 40 else { throw PDFLibraryError.noText }

            let id = UUID()
            let destination = pdfDirectory.appendingPathComponent("\(id.uuidString).pdf")
            if let data = try? Data(contentsOf: url) {
                try? data.write(to: destination, options: .atomic)
            }
            return PDFBook(id: id, title: title, fileName: url.lastPathComponent, pages: cleaned)
        }.value
    }

    /// OCR для сканированных PDF. Ограничение в 40 страниц защищает от
    /// многочасового распознавания на телефоне.
    private static func ocrPages(of pdf: PDFDocument) -> [String] {
        var pages: [String] = []
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else {
                pages.append("")
                continue
            }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 1, bounds.height > 1 else {
                pages.append("")
                continue
            }
            let ratio = min(2.0, 2000.0 / max(bounds.width, bounds.height))
            let size = CGSize(width: bounds.width * ratio, height: bounds.height * ratio)
            let image = page.thumbnail(of: size, for: .mediaBox)
            guard let cgImage = image.cgImage else {
                pages.append("")
                continue
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ru-RU", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            pages.append(lines.joined(separator: "\n"))
        }
        return pages
    }
}
