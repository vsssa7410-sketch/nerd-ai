import SwiftUI
import UniformTypeIdentifiers
import Foundation

struct LibraryView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var showImporter = false
    @State private var pendingDelete: PDFBook?

    var body: some View {
        NavigationStack {
            ZStack {
                NerdBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        Button {
                            showImporter = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .heavy))
                                Text("Добавить PDF")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(NerdTheme.background)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(NerdTheme.accent))
                        }
                        .buttonStyle(.plain)

                        if app.books.isEmpty {
                            emptyState
                        } else {
                            ForEach(app.books) { book in
                                bookRow(book)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Мои PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(NerdTheme.accent)
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                    app.importPDF(from: url)
                }
            case .failure(let error):
                app.presentBanner("Не удалось открыть файл: \(error.localizedDescription)")
            }
        }
        .confirmationDialog(
            "Удалить документ?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Удалить", role: .destructive) {
                if let book = pendingDelete {
                    app.removeBook(book)
                }
                pendingDelete = nil
            }
            Button("Отмена", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            if let book = pendingDelete {
                Text("«\(book.title)» исчезнет из приложения. Если по нему шёл экзамен, он остановится.")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(NerdTheme.accent)
            Text("Пока ни одного PDF")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(NerdTheme.ink)
            Text("Прикрепи учебник, конспект или инструкцию — NERD прочитает текст, ответит по нему и устроит экзамен с вопросами.")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(NerdTheme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(NerdTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(NerdTheme.stroke, lineWidth: 1))
        .padding(.top, 10)
    }

    private func bookRow(_ book: PDFBook) -> some View {
        HStack(spacing: 10) {
            Button {
                app.selectBook(book.id)
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(NerdTheme.surfaceHigh)
                            .frame(width: 42, height: 52)
                        Image(systemName: "doc.text.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(NerdTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.title)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(NerdTheme.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Text("\(book.pageCount) стр. · \(formattedCharacters(book.characterCount)) · \(formattedDate(book.addedAt))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NerdTheme.muted)
                            .lineLimit(1)
                        if app.activeBookID == book.id {
                            Label("Активен", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(NerdTheme.accent)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                pendingDelete = book
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(NerdTheme.muted)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(NerdTheme.surfaceHigh))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить \(book.title)")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(NerdTheme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    app.activeBookID == book.id ? NerdTheme.accent.opacity(0.35) : NerdTheme.stroke,
                    lineWidth: 1
                )
        )
    }

    private func formattedCharacters(_ count: Int) -> String {
        "\(count.formatted()) симв."
    }

    private func formattedDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
