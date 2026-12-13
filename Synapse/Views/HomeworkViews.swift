import SwiftUI

struct HomeworkView: View {
    @EnvironmentObject var store: AppStore
    @State private var add = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var query = ""
    @State private var filter = 0
    @State private var range = 1
    @State private var optionalOnly = false
    var cal: Calendar { SchoolClock.calendar(store.data.preferences.timeZoneID) }
    var items: [Homework] {
        SchoolClock.sorted(store.data.homework, now: Date()).filter {
            (!optionalOnly || $0.optional) && (query.isEmpty || ($0.subject + " " + $0.text).localizedCaseInsensitiveContains(query)) &&
            (filter == 0 ? $0.state != .done : filter == 1 ? $0.state == .ready : $0.state == .done)
        }
    }
    var body: some View {
        Screen(.tasks) {
            let limit = cal.date(byAdding: .day, value: [1,2,7][range], to: cal.startOfDay(for: Date())) ?? Date()
            let load = store.pending.filter { !$0.optional && $0.due < limit }
            let minutes = load.reduce(0) { $0 + $1.estimateMinutes }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(minutes == 0 && !load.isEmpty ? "—" : "\(minutes)").monospacedDigit().motionUpdate(minutes, numeric: true).font(.system(size: 66, weight: .bold, design: .rounded)).foregroundStyle(store.data.preferences.accent)
                Text("мин").font(.title2)
                let missing = load.filter { $0.estimateMinutes == 0 }.count
                Spacer()
                Kicker(missing == 0 ? "На задания" : "Без оценки · \(missing)")
            }
            if !store.automationEnabled {
                AutomationControl()
                if store.networkOffline && store.automationEnabled { Label("Нет интернета. Продолжу после подключения.", systemImage: "wifi.slash").font(.caption) }
            } else if let reason = store.queuePause {
                Text(reason).font(.footnote)
                NavigationLink("Настроить подключение", destination: AISettingsView())
            } else if store.tokensToday >= store.data.preferences.dailyTokenLimit {
                Text("Достигнут дневной лимит ИИ").font(.footnote)
            } else if store.remainingWork > 0 {
                HStack { ProgressView(); Text("В очереди · \(store.remainingWork)").contentTransition(.numericText()) }
                    .font(.subheadline)
            }
            if store.automationEnabled && store.pending.contains(where: { $0.state == .failed }) {
                Button("Повторить задания с ошибкой") { store.retryQueue() }.disabled(store.aiBusy)
            }
            Picker("Период", selection: $range) { Text("Сегодня").tag(0); Text("До завтра").tag(1); Text("7 дней").tag(2) }.pickerStyle(.segmented)
            Text("Учтены и просроченные задания.").font(.caption).foregroundStyle(.secondary)
            TextField("Предмет или условие", text: $query).textFieldStyle(.roundedBorder)
            HStack {
                Picker("Статус", selection: $filter) { Text("В работе").tag(0); Text("С ответом").tag(1); Text("Сделано").tag(2) }.pickerStyle(.segmented)
                Button("Необязательные", systemImage: optionalOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") { optionalOnly.toggle() }.labelStyle(.iconOnly).font(.title2).motionPulse(optionalOnly)
            }
            .animation(store.data.preferences.transition(reduced), value: filter)
            if optionalOnly { Kicker("Только необязательные") }
            if items.isEmpty { EmptyCard(title: "Заданий нет", detail: "Измените фильтр или добавьте задание.", symbol: "checkmark.circle") }
            let groups = Dictionary(grouping: items) { cal.startOfDay(for: $0.due) }
            ForEach(groups.keys.sorted(), id: \.self) { date in
                Text(date, format: .dateTime.weekday(.wide).day().month(.wide)).font(.headline)
                ForEach(Array((groups[date] ?? []).enumerated()), id: \.element.id) { rank, h in
                    NavigationLink { HomeworkDetail(id: h.id) } label: {
                        SectionBlock {
                            HStack {
                                Text(h.subject).font(.synapse(20, .bold))
                                Spacer()
                                Text(h.durationText).font(.caption.monospacedDigit())
                            }
                            Text(h.text).font(.body).lineLimit(3)
                            if !h.error.isEmpty { Text(h.error).font(.caption).foregroundStyle(.secondary).lineLimit(3) }
                            HStack {
                                Text(h.optional ? "Необязательно" : h.additional ? "Дополнительно" : label(h.state))
                                Spacer()
                                if h.due < Date() && h.state != .done { Text("Срок прошёл").foregroundStyle(.orange) }
                                Text(h.due, style: .time)
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(InkPress()).motionRow(.tasks, rank + 1)
                }
            }
            PrimaryButton(title: "Добавить задание", symbol: "plus") { add = true }
        }.motionUpdate(range).motionUpdate(filter).navigationTitle("ДЗ").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $add) { NavigationStack { HomeworkEditor() } }
    }
    private func label(_ state: WorkState) -> String {
        switch state { case .pending: return "Ожидает"; case .solving: return "В работе"; case .ready: return "Решение готово"; case .clarification: return "Нужно уточнение"; case .failed: return "Повторить запрос"; case .done: return "Выполнено" }
    }
}
struct HomeworkDetail: View {
    @EnvironmentObject var store: AppStore
    var id: String
    @State private var edit = false
    @State private var explanation = false
    @State private var independent = false
    @State private var hint = 0
    @State private var attachments: [SGOAttachment] = []
    var item: Homework? { store.data.homework.first { $0.id == id } }
    var body: some View {
        Screen(.detail) {
            if let h = item {
                GlowTitle(text: h.subject)
                if h.estimateMinutes > 0 {
                    Label(h.durationText, systemImage: "clock").font(.headline)
                    if let note = h.estimateNote { Text(note).font(.footnote).foregroundStyle(.secondary) }
                }
                SectionBlock { Text(h.text).font(.synapse(17)); Text("До " + h.due.formatted(date: .abbreviated, time: .shortened)).font(.synapse(12)).foregroundStyle(.secondary); Text("Источник: " + h.origin).font(.synapse(11)).foregroundStyle(.secondary) }
                if !h.error.isEmpty { SectionBlock { Label(h.state == .clarification ? "Нужно уточнение" : "Сообщение", systemImage: "info.circle"); Text(h.error).font(.synapse(14)).textSelection(.enabled)
                    if let retry = h.retryDate, store.automationEnabled {
                        Text("Повтор после " + retry.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                    }
                    if h.state == .clarification { Button("Добавить условие или материал") { edit = true } }
                } }
                if let model = h.solvedBy, h.state == .ready { Text("Решение · " + model).font(.caption).foregroundStyle(.secondary) }
                HStack {
                    Button(store.data.focus == nil ? "Фокус · 5 мин" : "К таймеру", systemImage: "play.fill") { store.startFocus(h, minutes: 5) }
                    if store.data.focus == nil { Spacer(); Button("10 мин") { store.startFocus(h, minutes: 10) } }
                }.frame(minHeight: 44)
                if let spent = h.spentSeconds { Text("В фокусе · \(spent/60) мин \(spent%60) с").font(.caption) }
                if let history = h.revisions, !history.isEmpty {
                    DisclosureGroup("Ранние версии") {
                        ForEach(history.indices, id: \.self) { i in
                            Text(history[i].subject + " · " + history[i].due.formatted() + "\n" + history[i].text).font(.callout)
                        }
                    }
                }
                Toggle("Решаю сам", isOn: $independent)
                if independent {
                    let steps = h.explanation.split(separator: "\n").map(String.init)
                    let tips = steps.isEmpty ? ["Выделите, что дано и что нужно найти.", "Запишите правило или формулу, которая их связывает.", "Сверьте ответ с условием."] : steps
                    ForEach(Array(tips.prefix(hint).indices), id: \.self) { index in Text(tips[index]) }
                    Button("Следующая подсказка") { hint += 1 }.disabled(hint >= tips.count)
                } else if !h.solution.isEmpty {
                    Picker("Ответ", selection: $explanation) { Text("Для записи").tag(false); Text("Объяснение").tag(true) }.pickerStyle(.segmented)
                    SectionBlock { Text(explanation ? h.explanation : h.solution).font(.synapse(16, .medium)).textSelection(.enabled) }
                    Text("Сверьте ответ с условием. В решении возможны ошибки.").font(.synapse(11)).foregroundStyle(.secondary)
                    ShareLink(item: explanation ? h.explanation : h.solution) { Label("Поделиться ответом", systemImage: "square.and.arrow.up") }
                }
                ForEach(store.data.materials.filter { h.sourceIDs.contains($0.id) }) { m in NavigationLink(m.title) { MaterialDetail(id: m.id) } }
                if let remoteID = h.remoteID, let studentID = store.data.school.studentID {
                    Button("Найти вложения СГО", systemImage: "paperclip") { Task { do { attachments = try await SGOService.shared.attachments(assignment: remoteID, studentID: studentID); if attachments.isEmpty { store.notice = "У этого задания нет вложений" } } catch { store.notice = error.localizedDescription } } }
                    ForEach(attachments) { a in Button(a.name, systemImage: "arrow.down.doc") { Task { do { let url = try await SGOService.shared.download(a); let old = Set(store.data.materials.map(\.id)); await store.importMaterial(url: url, subject: h.subject, kind: .document); if let imported = store.data.materials.first(where: { !old.contains($0.id) }), let i = store.data.homework.firstIndex(where: { $0.id == id }) { store.data.homework[i].sourceIDs.append(imported.id)
                    if store.data.homework[i].state != .done && store.data.homework[i].state != .ready && store.data.homework[i].solution.isEmpty { store.data.homework[i].invalidateSolution() }
                    store.save(); store.startAutomation() }; try? FileManager.default.removeItem(at: url) } catch { store.notice = error.localizedDescription } } } }
                }
                if h.state == .solving { ProgressView("Идёт разбор…").motionRow(.detail, 0); Button("Отменить запрос") { store.cancelSolution() } }
                else if h.state != .done && !independent { PrimaryButton(title: h.solution.isEmpty ? "Разобрать задание" : "Решить заново", symbol: "text.book.closed") { store.requestSolution(id) }.disabled(store.aiBusy) }
                Button(h.state == .done ? "Вернуть в работу" : "Выполнено", systemImage: "checkmark.circle") { AudioManager.shared.play(h.state == .done ? "archive" : "check"); store.complete(id) }.buttonStyle(.borderedProminent).motionPulse(h.state == .done)
                Text("Отметку увидите только вы в Synapse.").font(.synapse(11)).foregroundStyle(.secondary)
                Button("Изменить условие / ответ", systemImage: "pencil") { edit = true }
                Button("Задать вопрос", systemImage: "bubble.left") {
                    store.chatDraft = store.data.preferences.sendSchoolContext ? h.subject + " · " + h.text + "\n" : ""
                    store.showChat = true
                }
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
    var quickEntry = false
    private enum Input: Hashable { case subject, detail }
    @FocusState private var focused: Input?
    @State private var subject = ""
    @State private var text = ""
    @State private var due = Date().addingTimeInterval(86400)
    @State private var optional = false
    @State private var additional = true
    @State private var minutes = 20
    @State private var difficulty = 2
    @State private var manualTime = false
    @State private var solution = ""
    @State private var selected: Set<String> = []
    var body: some View {
        Form {
            Section("Условие") { TextField("Предмет", text: $subject).focused($focused, equals: .subject).submitLabel(.next).onSubmit { focused = .detail }; TextField("Что задано?", text: $text, axis: .vertical).focused($focused, equals: .detail).lineLimit(4...12); DatePicker("Срок", selection: $due) }
            Toggle("Указать время вручную", isOn: $manualTime)
            if manualTime { Stepper("\(minutes) мин", value: $minutes, in: 1...240) }
            Picker("Сложность", selection: $difficulty) {
                Text("Легко").tag(1); Text("Обычно").tag(2); Text("Сложно").tag(3)
            }
            Section { Toggle("Дополнительное ДЗ", isOn: $additional); Toggle("Необязательное", isOn: $optional) }
            Section("Материалы для решения") {
                ForEach(store.data.materials) { m in Button { if selected.contains(m.id) { selected.remove(m.id) } else { selected.insert(m.id) } } label: { HStack { Text(m.title); Spacer(); if selected.contains(m.id) { Image(systemName: "checkmark") } } } }
            }
            if existing != nil { Section("Можно поправить чистовой ответ") { TextEditor(text: $solution).frame(minHeight: 140) } }
        }.motionStage(.editor).navigationTitle(existing == nil ? "Новое задание" : "Изменить задание")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена", systemImage: "xmark") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Сохранить", systemImage: "checkmark") { save() }.disabled(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) } }
            .onAppear {
                if let e = existing { subject = e.subject; text = e.text; due = e.due; optional = e.optional; additional = e.additional; manualTime = e.manualMinutes == true; minutes = e.estimateMinutes > 0 ? min(e.estimateMinutes, 240) : 20; difficulty = e.difficulty ?? 2; solution = e.solution; selected = Set(e.sourceIDs) }
                else {
                    text = initialText; subject = initialSubject
                    if quickEntry { focused = initialSubject.isEmpty ? .subject : .detail }
                    if let id = initialSourceID { selected.insert(id) }
                    if let date = initialDueDate { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: store.data.preferences.timeZoneID); f.dateFormat = "yyyy-MM-dd HH:mm"; if let value = f.date(from: date + " 23:59") { due = value } }
                }
            }
    }
    private func save() {
        var h = existing ?? Homework(subject: subject, text: text, due: due)
        let changed = h.subject != subject || h.text != text || Set(h.sourceIDs) != selected
        h.subject = subject; h.text = text; h.due = due; h.optional = optional; h.additional = additional; h.manualMinutes = manualTime; h.estimateMinutes = manualTime ? minutes : 0; h.difficulty = difficulty; h.sourceIDs = Array(selected); h.solution = solution
        if changed && h.state != .done { h.invalidateSolution() }
        else if h.state != .done && !h.solution.isEmpty { h.state = .ready; h.error = "" }
        else if h.solution.isEmpty && h.state == .ready { h.invalidateSolution() }
        h.estimate(using: store.data.homework)
        h.updatedAt = Date(); if existing?.origin == "СГО 73" && changed { h.origin = "СГО 73 · изменено вручную" }
        store.upsert(h); dismiss()
    }
}
