import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import QuickLook

struct SourcesView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var mode = 0
    var materials: [Material] {
        let seen = Set(store.data.reviewed ?? [])
        return store.data.materials.reversed().filter { m in
            let check = (m.text.isEmpty && m.kind != .link) || m.text.hasPrefix("[Есть неуверенно")
            return (query.isEmpty || (m.title + " " + m.subject + " " + m.text).localizedCaseInsensitiveContains(query)) &&
                (mode == 0 || (mode == 1 && !seen.contains(m.id)) || (mode == 2 && !seen.contains(m.id) && check) || (mode == 3 && seen.contains(m.id)))
        }
    }
    var body: some View {
        Screen(.inbox) {
            GlowTitle(text: "Входящие", size: 33)
            NavigationLink { Bookshelf() } label: {
                Label("Учебники", systemImage:"books.vertical.fill").font(.headline)
                Spacer()
                Text(String(store.data.materials.filter { $0.kind == .textbook }.count)).monospacedDigit()
                Image(systemName:"chevron.right").font(.caption)
            }.padding().background(.secondary.opacity(0.09),in:RoundedRectangle(cornerRadius:18))
            TextField("Поиск по тексту и файлам", text: $query).textFieldStyle(.roundedBorder)
            Picker("Показать", selection: $mode) {
                Text("Все").tag(0); Text("Новые").tag(1); Text("Проверить").tag(2); Text("Архив").tag(3)
            }.pickerStyle(.segmented).motionUpdate(mode)
            if mode != 3 {
                ForEach(store.pending.filter { $0.state == .clarification || $0.state == .failed }) { h in
                    NavigationLink { HomeworkDetail(id: h.id) } label: { Label(h.subject + " · " + h.error, systemImage: "exclamationmark.triangle").lineLimit(2) }
                }
            }
            if materials.isEmpty { EmptyCard(title: "Нет материалов", detail: "Добавьте фото, ссылку или документ.", symbol: "tray") }
            ForEach(Array(materials.enumerated()), id: \.element.id) { rank, m in
                let read = store.data.reviewed?.contains(m.id) == true
                HStack {
                    NavigationLink { MaterialDetail(id: m.id) } label: {
                        SectionBlock {
                            Kicker(m.kind.rawValue + "  /  " + (m.subject.isEmpty ? m.created.formatted(date: .numeric, time: .omitted) : m.subject))
                            Text(m.title).font(.synapse(18, .bold))
                            Text(m.text.isEmpty ? m.url ?? "Проверьте оригинал" : m.text).font(.callout).lineLimit(2).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(InkPress()).motionRow(.inbox, rank + 1)
                    Button {
                        var seen = Set(store.data.reviewed ?? [])
                        if read { seen.remove(m.id) } else { seen.insert(m.id) }
                        store.data.reviewed = Array(seen); store.save()
                    } label: { Image(systemName: read ? "arrow.uturn.backward" : "archivebox").frame(width: 44, height: 44) }.motionPulse(read).accessibilityLabel(read ? "Вернуть" : "В архив")
                }
            }
            PrimaryButton(title: "Добавить материал", symbol: "plus") { store.showCapture = true }
            NavigationLink("Найти учебник в открытом каталоге", destination: BookSearchView())
        }
    }
}
struct MaterialDetail: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var id: String
    @State private var editText = ""
    @State private var subject = ""
    @State private var preview: URL?
    @State private var addHomework = false
    @State private var parsed: SchedulePayload?
    @State private var showReview = false
    @State private var confirmDelete = false
    @State private var suggestion: MaterialSuggestion?
    var material: Material? { store.data.materials.first { $0.id == id } }
    var body: some View {
        Screen(.material) {
            if let m = material {
                GlowTitle(text: m.title, size: 28)
                TextField("Предмет", text: $subject).textFieldStyle(.roundedBorder)
                if let url = Disk.materialURL(m) { Button("Открыть оригинал", systemImage: "doc.viewfinder") { preview = url }; ShareLink(item: url) { Label("Поделиться файлом", systemImage: "square.and.arrow.up") } }
                if let address = m.url, let u = URL(string: address) { Link("Открыть источник", destination: u) }
                Text("Распознанный текст — можно исправить").font(.synapse(13)).foregroundStyle(.secondary)
                TextEditor(text: $editText).frame(minHeight: 230).scrollContentBackground(.hidden).padding(10).background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                Button("Сохранить текст и предмет", systemImage: "checkmark") { save() }.buttonStyle(.bordered)
                Button("Найти предмет и срок в тексте", systemImage: "doc.text.viewfinder") {
                    save(); Task { do { if let m = material { suggestion = try await store.classify(material: m) } } catch { store.notice = error.localizedDescription } }
                }.disabled(store.aiBusy || editText.isEmpty)
                if let suggestion {
                    SectionBlock {
                        Text(suggestion.title).font(.synapse(18, .bold))
                        Text("Предмет: \(suggestion.subject.isEmpty ? "нужно уточнить" : suggestion.subject) · срок: \(suggestion.dueDate ?? "уточни")").font(.synapse(12))
                        if let q = suggestion.question { Text(q).font(.synapse(13)).foregroundStyle(.secondary) }
                        Button("Принять предмет") { subject = suggestion.subject; save() }.disabled(suggestion.subject.isEmpty)
                        Text("Проверьте предмет и дату перед сохранением.").font(.synapse(11)).foregroundStyle(.secondary)
                    }
                }
                PrimaryButton(title: "Создать ДЗ из материала", symbol: "plus") { save(); addHomework = true }
                Button("Распознать как расписание", systemImage: "calendar.badge.plus") {
                    save(); Task { do { if let current = material { parsed = try await store.parseSchedule(material: current); showReview = true } } catch { store.notice = error.localizedDescription } }
                }.disabled(store.aiBusy || editText.isEmpty)
                Button("Удалить материал", role: .destructive) { confirmDelete = true }
            }
        }.navigationTitle("Материал").navigationBarTitleDisplayMode(.inline)
            .onAppear { editText = material?.text ?? ""; subject = material?.subject ?? "" }
            .quickLookPreview($preview)
            .sheet(isPresented: $addHomework) { NavigationStack { HomeworkEditor(initialSourceID: id, initialText: editText, initialSubject: subject, initialDueDate: suggestion?.dueDate) } }
            .sheet(isPresented: $showReview) { if let parsed { NavigationStack { ScheduleReview(payload: parsed) } } }
            .confirmationDialog("Удалить файл и распознанный текст?", isPresented: $confirmDelete) { Button("Удалить", role: .destructive) { store.deleteMaterial(id); dismiss() } }
    }
    func save() { if let i = store.data.materials.firstIndex(where: { $0.id == id }) { store.data.materials[i].text = editText; store.data.materials[i].subject = subject; store.save(); store.reconsiderBook(store.data.materials[i]) } }
}
struct CaptureView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var subject = ""
    @State private var kind: SourceKind = .document
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var camera = false
    @State private var files = false
    @State private var manual = false
    @State private var link = ""
    @State private var linkTitle = ""
    var body: some View {
        Form {
            Section("Куда добавить") { TextField("Предмет (можно позже)", text: $subject); Picker("Тип", selection: $kind) { ForEach(SourceKind.allCases, id: \.self) { Text($0.rawValue).tag($0) } } }
            Section("Материал") {
                Button("Сфотографировать", systemImage: "camera") { if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true } else { store.notice = "Камера доступна на физическом iPhone. Здесь выбери фото." } }
                PhotosPicker(selection: $selectedPhoto, matching: .images) { Label("Выбрать фото", systemImage: "photo") }
                Button("Добавить файл / учебник", systemImage: "doc.badge.plus") { files = true }
                Button("Записать ДЗ вручную", systemImage: "square.and.pencil") { manual = true }
            }
            Section("Ссылка") {
                TextField("Название", text: $linkTitle)
                TextField("https://…", text: $link).keyboardType(.URL).textInputAutocapitalization(.never)
                Button("Сохранить ссылку") {
                    guard let u = URL(string: link), ["https", "http"].contains(u.scheme ?? ""), u.host != nil else { store.notice = "Введи полный адрес сайта"; return }
                    store.data.materials.append(Material(title: linkTitle.isEmpty ? u.host! : linkTitle, subject: subject, kind: .link, url: link, text: "")); store.save(); dismiss()
                }.disabled(link.isEmpty)
                Text("Ссылка сохраняется как источник. Для анализа закрытой страницы загрузи файл или вставь её текст.").font(.caption)
            }
            if store.busy { ProgressView("Сохраняю и распознаю…").motionRow(.inbox, 0) }
        }.motionStage(.editor).navigationTitle("Добавить в SYNAPSE").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть", systemImage: "xmark") { dismiss() } } }
            .onAppear {
                if store.captureCameraImmediately { store.captureCameraImmediately = false; if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true } }
            }
            .disabled(store.busy)
            .fileImporter(isPresented: $files, allowedContentTypes: [.pdf, .plainText, .image, .data], allowsMultipleSelection: true) { result in
                Task { do { for url in try result.get() { await store.importMaterial(url: url, subject: subject, kind: kind) }; dismiss() } catch { store.notice = error.localizedDescription } }
            }
            .onChange(of: selectedPhoto) { _, value in Task { do { if let bytes = try await value?.loadTransferable(type: Data.self), let image = UIImage(data: bytes) { await importImage(image) } } catch { store.notice = error.localizedDescription } } }
            .fullScreenCover(isPresented: $camera) { CameraPicker { image in camera = false; if let image { Task { await importImage(image) } } }.ignoresSafeArea() }
            .sheet(isPresented: $manual) { NavigationStack { HomeworkEditor() } }
    }
    private func importImage(_ image: UIImage) async {
        guard let bytes = image.jpegData(compressionQuality: 0.9) else { store.notice = "Не удалось прочитать фото"; return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        do { try bytes.write(to: u, options: .completeFileProtectionUntilFirstUserAuthentication); await store.importMaterial(url: u, subject: subject, kind: .photo); try? FileManager.default.removeItem(at: u); dismiss() } catch { store.notice = error.localizedDescription }
    }
}
struct CameraPicker: UIViewControllerRepresentable {
    var completion: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion) }
    func makeUIViewController(context: Context) -> UIImagePickerController { let p = UIImagePickerController(); p.sourceType = .camera; p.delegate = context.coordinator; return p }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (UIImage?) -> Void
        init(_ c: @escaping (UIImage?) -> Void) { completion = c }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { completion(info[.originalImage] as? UIImage) }
    }
}

struct Bookshelf: View {
    @EnvironmentObject var store:AppStore
    @State private var subject = ""
    @State private var query = ""
    @State private var importing = false
    var body: some View {
        let books = store.data.materials.filter { m in
            m.kind == .textbook && (query.isEmpty || m.title.localizedCaseInsensitiveContains(query) ||
                m.subject.localizedCaseInsensitiveContains(query) || m.text.localizedCaseInsensitiveContains(query))
        }
        let groups = Dictionary(grouping:books) { $0.subject.isEmpty ? "Без предмета" : $0.subject }
        List {
            Section {
                HStack {
                    TextField("Предмет",text:$subject)
                    Menu {
                        ForEach(Set(store.effectiveLessons.map(\.subject)).sorted(),id:\.self) { s in Button(s) { subject = s } }
                    } label: { Image(systemName:"list.bullet") }
                }
                Button("Добавить PDF, текст или фото",systemImage:"plus.circle.fill") { importing = true }
                    .disabled(subject.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || store.busy)
                NavigationLink("Поиск по открытому каталогу") { BookSearchView() }
            } footer: {
                Text("Выберите предмет из расписания или впишите вручную. Для сканов укажите в задании номер страницы PDF.")
            }
            if store.busy { ProgressView() }
            ForEach(groups.keys.sorted(),id:\.self) { key in
                Section(key) {
                    ForEach(groups[key] ?? []) { m in
                        NavigationLink { MaterialDetail(id:m.id) } label: {
                            HStack {
                                Image(systemName:"book.closed.fill").font(.title2).foregroundStyle(store.data.preferences.accent)
                                VStack(alignment:.leading) {
                                    Text(m.title).font(.headline).lineLimit(2)
                                    Text(m.text.isEmpty ? "Без текста · распознавание по странице" : "Доступен поиск по тексту").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical,4)
                        }
                    }
                }
            }
        }
        .navigationTitle("Учебники").searchable(text:$query,prompt:"Предмет, название, упражнение")
        .fileImporter(isPresented:$importing,allowedContentTypes:[.pdf,.plainText,.image],allowsMultipleSelection:true) { result in
            let key = subject.trimmingCharacters(in:.whitespacesAndNewlines)
            Task {
                do { for url in try result.get() { await store.importMaterial(url:url,subject:key,kind:.textbook) } }
                catch { store.notice = error.localizedDescription }
            }
        }
    }
}
