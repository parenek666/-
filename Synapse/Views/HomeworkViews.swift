import SwiftUI

struct HomeworkView: View {
    @EnvironmentObject var store: AppStore
    @State private var add = false
    @State private var query = ""
    @State private var filter = 0
    var items: [Homework] {
        SchoolClock.sorted(store.data.homework, now: Date()).filter {
            (query.isEmpty || ($0.subject + " " + $0.text).localizedCaseInsensitiveContains(query)) &&
            (filter == 0 ? $0.state != .done : filter == 1 ? $0.state == .ready : $0.state == .done)
        }
    }
    var body: some View {
        Screen {
            GlowTitle(text: "Разберёмся\nс домашкой.")
            Picker("Фильтр", selection: $filter) { Text("Активные").tag(0); Text("Готовы").tag(1); Text("Выполнены").tag(2) }.pickerStyle(.segmented)
            if items.isEmpty { EmptyCard(title: "Пока пусто", detail: "Задания появятся из СГО или после добавления вручную.", symbol: "checkmark.circle") }
            ForEach(items) { h in
                NavigationLink { HomeworkDetail(id: h.id) } label: {
                    GlassCard { HStack { Text(h.subject).font(.synapse(19, .bold)); Spacer(); Image(systemName: h.state == .done ? "checkmark.circle.fill" : h.state == .ready ? "sparkles" : "circle") }; Text(h.text).font(.synapse(14, .medium)).lineLimit(3).padding(.top, 3); HStack { Text(h.due, style: .date); Spacer(); Text(label(h.state)) }.font(.synapse(11)).foregroundStyle(.secondary); if h.additional || h.optional { Text(h.optional ? "Необязательное" : "Дополнительное").font(.synapse(10)).foregroundStyle(.secondary) } }
                }.buttonStyle(.plain)
            }
            PrimaryButton(title: "Добавить задание", symbol: "plus") { add = true }
        }.navigationTitle("ДЗ").navigationBarTitleDisplayMode(.inline).searchable(text: $query, prompt: "Предмет или условие")
            .sheet(isPresented: $add) { NavigationStack { HomeworkEditor() } }
    }
    private func label(_ state: WorkState) -> String {
        switch state { case .pending: return "Ожидает"; case .solving: return "ИИ работает"; case .ready: return "Решение готово"; case .clarification: return "Нужно уточнение"; case .failed: return "Повторить запрос"; case .done: return "Выполнено" }
    }
}
struct HomeworkDetail: View {
    @EnvironmentObject var store: AppStore
    var id: String
    @State private var edit = false
    @State private var explanation = false
    @State private var attachments: [SGOAttachment] = []
    var item: Homework? { store.data.homework.first { $0.id == id } }
    var body: some View {
        Screen {
            if let h = item {
                GlowTitle(text: h.subject)
                GlassCard { Text(h.text).font(.synapse(17)); Text("До " + h.due.formatted(date: .abbreviated, time: .shortened)).font(.synapse(12)).foregroundStyle(.secondary); Text("Источник: " + h.origin).font(.synapse(11)).foregroundStyle(.secondary) }
                if !h.error.isEmpty { GlassCard { Label(h.state == .clarification ? "Нужно уточнение" : "Сообщение", systemImage: "info.circle"); Text(h.error).font(.synapse(14)).textSelection(.enabled) } }
                if !h.solution.isEmpty {
                    Picker("Ответ", selection: $explanation) { Text("Для записи").tag(false); Text("Объяснение").tag(true) }.pickerStyle(.segmented)
                    GlassCard { Text(explanation ? h.explanation : h.solution).font(.synapse(16, .medium)).textSelection(.enabled) }
                    Text("Проверь решение перед использованием: ИИ может ошибаться.").font(.synapse(11)).foregroundStyle(.secondary)
                    ShareLink(item: explanation ? h.explanation : h.solution) { Label("Поделиться ответом", systemImage: "square.and.arrow.up") }
                }
                ForEach(store.data.materials.filter { h.sourceIDs.contains($0.id) }) { m in NavigationLink(m.title) { MaterialDetail(id: m.id) } }
                if let remoteID = h.remoteID, let studentID = store.data.school.studentID {
                    Button("Найти вложения СГО", systemImage: "paperclip") { Task { do { attachments = try await SGOService.shared.attachments(assignment: remoteID, studentID: studentID); if attachments.isEmpty { store.notice = "У этого задания нет вложений" } } catch { store.notice = error.localizedDescription } } }
                    ForEach(attachments) { a in Button(a.name, systemImage: "arrow.down.doc") { Task { do { let url = try await SGOService.shared.download(a); let old = Set(store.data.materials.map(\.id)); await store.importMaterial(url: url, subject: h.subject, kind: .document); if let imported = store.data.materials.first(where: { !old.contains($0.id) }), let i = store.data.homework.firstIndex(where: { $0.id == id }) { store.data.homework[i].sourceIDs.append(imported.id); store.save() }; try? FileManager.default.removeItem(at: url) } catch { store.notice = error.localizedDescription } } } }
                }
                if h.state == .solving { ProgressView("ИИ готовит решение…") }
                else { PrimaryButton(title: h.solution.isEmpty ? "Разобрать с ИИ" : "Решить заново", symbol: "sparkles") { Task { await store.solve(id) } }.disabled(store.aiBusy) }
                Button(h.state == .done ? "Вернуть в работу" : "Выполнено", systemImage: "checkmark.circle") { store.complete(id) }.buttonStyle(.borderedProminent)
                Text("Отметка «Выполнено» сохраняется в SYNAPSE. Сайт СГО не изменяется.").font(.synapse(11)).foregroundStyle(.secondary)
                Button("Изменить условие / ответ", systemImage: "pencil") { edit = true }
                Button("Уточнить у ИИ", systemImage: "bubble.left") { store.showChat = true }
            } else { Text("Задание удалено") }
        }.navigationTitle("Задание").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $edit) { NavigationStack { HomeworkEditor(existing: item) } }
    }
}
struct HomeworkEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var existing: Homework?
    var initialSourceID: String?
    var initialText: String = ""
    var initialSubject: String = ""
    var initialDueDate: String?
    @State private var subject = ""
    @State private var text = ""
    @State private var due = Date().addingTimeInterval(86400)
    @State private var optional = false
    @State private var additional = true
    @State private var minutes = 20
    @State private var solution = ""
    @State private var selected: Set<String> = []
    var body: some View {
        Form {
            Section("Условие") { TextField("Предмет", text: $subject); TextField("Что задано?", text: $text, axis: .vertical).lineLimit(4...12); DatePicker("Срок", selection: $due); Stepper("Около \(minutes) минут", value: $minutes, in: 5...240, step: 5) }
            Section { Toggle("Дополнительное ДЗ", isOn: $additional); Toggle("Необязательное", isOn: $optional) }
            Section("Материалы для решения") {
                ForEach(store.data.materials) { m in Button { if selected.contains(m.id) { selected.remove(m.id) } else { selected.insert(m.id) } } label: { HStack { Text(m.title); Spacer(); if selected.contains(m.id) { Image(systemName: "checkmark") } } } }
            }
            if existing != nil { Section("Можно поправить чистовой ответ") { TextEditor(text: $solution).frame(minHeight: 140) } }
        }.navigationTitle(existing == nil ? "Новое задание" : "Изменить задание")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена", systemImage: "xmark") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Сохранить", systemImage: "checkmark") { save() }.disabled(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } }
            .onAppear {
                if let e = existing { subject = e.subject; text = e.text; due = e.due; optional = e.optional; additional = e.additional; minutes = e.estimateMinutes; solution = e.solution; selected = Set(e.sourceIDs) }
                else {
                    text = initialText; subject = initialSubject
                    if let id = initialSourceID { selected.insert(id) }
                    if let date = initialDueDate { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: store.data.preferences.timeZoneID); f.dateFormat = "yyyy-MM-dd HH:mm"; if let value = f.date(from: date + " 23:59") { due = value } }
                }
            }
    }
    private func save() {
        var h = existing ?? Homework(subject: subject, text: text, due: due)
        let changed = h.subject != subject || h.text != text || Set(h.sourceIDs) != selected
        h.subject = subject; h.text = text; h.due = due; h.optional = optional; h.additional = additional; h.estimateMinutes = minutes; h.sourceIDs = Array(selected); h.solution = solution
        if changed && h.state != .done { h.state = .pending; h.solution = ""; h.explanation = ""; h.error = "" }
        h.updatedAt = Date(); if existing?.origin == "СГО 73" && changed { h.origin = "СГО 73 · изменено вручную" }
        store.upsert(h); dismiss()
    }
}
