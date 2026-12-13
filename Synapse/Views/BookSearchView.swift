import SwiftUI

struct BookSearchView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var books: [BookResult] = []
    @State private var loading = false
    @State private var searched = false
    var body: some View {
        Screen(.books) {
            GlowTitle(text: "Поиск учебника")
            TextField("Автор, название, класс", text: $query).textFieldStyle(.roundedBorder)
            PrimaryButton(title: "Искать в Open Library", symbol: "magnifyingglass") {
                loading = true; Task { defer { loading = false; searched = true }; do { books = try await BookSearch.find(query) } catch { store.notice = error.localizedDescription } }
            }.disabled(query.isEmpty || loading)
            if loading { ProgressView("Ищу в каталоге…").motionRow(.books, 0) }
            if searched && books.isEmpty { Text("Ничего не найдено. Можно добавить PDF или фото страницы.").font(.synapse(14)).foregroundStyle(.secondary) }
            ForEach(Array(books.enumerated()), id: \.element.id) { rank, b in SectionBlock {
                Text(b.title).font(.synapse(19, .bold)); Text(b.author).font(.synapse(12)).foregroundStyle(.secondary)
                Text(b.publiclyReadable ? "В каталоге доступно публичное чтение" : "Карточка книги").font(.synapse(11)).foregroundStyle(.secondary)
                Link("Открыть книгу", destination: b.url)
                Button("Сохранить ссылку в исходники") { store.data.materials.append(Material(title: b.title, subject: "", kind: .link, url: b.url.absoluteString, text: "")); store.save(); store.notice = "Источник сохранён. Можно добавить файл или снимок страницы." }
            }.motionRow(.books, rank + 1) }
            Text("Полный текст есть не у всех книг.").font(.synapse(11)).foregroundStyle(.secondary)
        }.navigationTitle("Поиск учебника").navigationBarTitleDisplayMode(.inline)
    }
}
