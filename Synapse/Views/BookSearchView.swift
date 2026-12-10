import SwiftUI

struct BookSearchView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var books: [BookResult] = []
    @State private var loading = false
    @State private var searched = false
    var body: some View {
        Screen {
            GlowTitle(text: "Найдём\nисточник.")
            TextField("Автор, название, класс", text: $query).textFieldStyle(.roundedBorder)
            PrimaryButton(title: "Искать в Open Library", symbol: "magnifyingglass") {
                loading = true; Task { defer { loading = false; searched = true }; do { books = try await BookSearch.find(query) } catch { store.notice = error.localizedDescription } }
            }.disabled(query.isEmpty || loading)
            if loading { ProgressView() }
            if searched && books.isEmpty { Text("Совпадений нет. Добавь свой PDF или фото нужной страницы.").font(.synapse(14)).foregroundStyle(.secondary) }
            ForEach(books) { b in GlassCard {
                Text(b.title).font(.synapse(19, .bold)); Text(b.author).font(.synapse(12)).foregroundStyle(.secondary)
                Text(b.publiclyReadable ? "В каталоге доступно публичное чтение" : "Карточка книги · доступность уточни на сайте").font(.synapse(11)).foregroundStyle(.secondary)
                Link("Открыть книгу", destination: b.url)
                Button("Сохранить ссылку в исходники") { store.data.materials.append(Material(title: b.title, subject: "", kind: .link, url: b.url.absoluteString, text: "")); store.save(); store.notice = "Источник сохранён. Для анализа добавь доступный файл или страницу." }
            } }
            Text("Каталог не гарантирует наличие нужного российского учебника. SYNAPSE не выдаёт отсутствующую страницу за найденную.").font(.synapse(11)).foregroundStyle(.secondary)
        }.navigationTitle("Поиск учебника").navigationBarTitleDisplayMode(.inline)
    }
}
