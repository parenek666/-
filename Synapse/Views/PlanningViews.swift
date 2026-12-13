import SwiftUI

struct PlanView: View {
    @EnvironmentObject var store: AppStore
    @State private var addBlock = false
    @State private var editing: PersonalBlock?
    @State private var removing: PersonalBlock?
    @State private var confirmExport = false
    @State private var exportItems: [PlanItem] = []
    @State private var title = "Зал"
    @State private var start = Date().addingTimeInterval(3600)
    @State private var end = Date().addingTimeInterval(7200)
    var body: some View {
        Screen(.plan) {
            GlowTitle(text: "План дня")
            let planned = store.plan
            let free = store.freeMinutes(around: planned, now: Date())
            Kicker("Свободно до 22:00 · \(free / 60) ч \(free % 60) мин").motionUpdate(free, numeric: true)
            let waiting = store.pending.filter { !$0.optional && $0.estimateMinutes == 0 }
            if !waiting.isEmpty { Text("Пока без оценки · " + waiting.map(\.subject).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary) }
            let skipped = store.pending.filter { h in !h.optional && h.estimateMinutes > 0 && !planned.contains { $0.homeworkID == h.id } }
            Text("\(planned.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }) мин").font(.largeTitle.bold()).foregroundStyle(store.data.preferences.accent)
            if !skipped.isEmpty { Text("Не помещается до 22:00 · " + skipped.map(\.subject).joined(separator: ", ")).foregroundStyle(.orange) }
            if store.data.personal.contains(where: { a in store.data.personal.contains { b in a.id != b.id && a.start < b.end && b.start < a.end } || store.effectiveLessons.contains { a.start < $0.end && $0.start < a.end } }) {
                Label("В планах есть пересечения", systemImage: "exclamationmark.triangle")
            }
            Text("План учитывает уроки и личные дела. Между заданиями остаётся 5 минут. Чтобы выделить время на дорогу, добавьте его в личные дела.").font(.synapse(13)).foregroundStyle(.secondary)
            ForEach(Array(planned.enumerated()), id: \.element.id) { rank, item in NavigationLink { if let id = item.homeworkID { HomeworkDetail(id: id) } } label: { SectionBlock { HStack { Text(item.start, style: .time); Text("–"); Text(item.end, style: .time) }.font(.synapse(12)).foregroundStyle(.secondary); Text(item.title).font(.synapse(21, .bold)) } }.buttonStyle(InkPress()).motionRow(.plan, rank + 1) }
            Text("Личное время").font(.synapse(20, .bold))
            ForEach(store.data.personal.sorted { $0.start < $1.start }) { b in SectionBlock { Text(b.title).font(.synapse(19, .bold)); Text("\(b.start.formatted()) — \(b.end.formatted(date: .omitted, time: .shortened))").font(.synapse(12)); HStack {
                Button("Изменить") { editing = b; title = b.title; start = b.start; end = b.end; addBlock = true }
                Spacer()
                Button("Убрать", role: .destructive) { removing = b }
            } } }
            Button("Запланировать личное время", systemImage: "plus") { editing = nil; title = ""; start = Date().addingTimeInterval(3600); end = start.addingTimeInterval(3600); addBlock = true }
            PrimaryButton(title: "Экспорт в календарь", symbol: "calendar.badge.plus") { exportItems = planned; confirmExport = true }
                .disabled(planned.isEmpty)
                .confirmationDialog("Записать в календарь событий · \(exportItems.count)?", isPresented: $confirmExport) {
                    Button("Записать") {
                        Task {
                            do {
                                let count = try await SystemServices.exportPlan(exportItems, calendarID: store.data.preferences.calendarID)
                                store.notice = "Сохранено событий · \(count)"
                            } catch { store.notice = error.localizedDescription }
                        }
                    }
                }
            NavigationLink("Выбрать календарь", destination: CalendarSettingsView())
        }.navigationTitle("План дня").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Убрать из плана SYNAPSE?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { block in
                Button("Убрать", role: .destructive) { store.data.personal.removeAll { $0.id == block.id }; store.save() }
            }
            .sheet(isPresented: $addBlock) { NavigationStack { Form { TextField("Название", text: $title); DatePicker("С", selection: $start); DatePicker("До", selection: $end) }.navigationTitle("Личное время").toolbar { Button("Сохранить") {
                    if let id = editing?.id, let i = store.data.personal.firstIndex(where: { $0.id == id }) {
                        store.data.personal[i].title = title; store.data.personal[i].start = start; store.data.personal[i].end = end
                    } else { store.data.personal.append(PersonalBlock(title: title, start: start, end: end)) }
                    store.save(); addBlock = false
                }.disabled(title.isEmpty || end <= start); Button("Отмена") { addBlock = false } } } }
    }
}
struct ChatView: View {
    @EnvironmentObject var store: AppStore
    @State private var prompt = ""
    @State private var clear = false
    var body: some View {
        ZStack { Atmosphere(); ScrollViewReader { reader in
            ScrollView { LazyVStack(alignment: .leading, spacing: 16) {
                if store.data.chat.isEmpty { EmptyCard(title: "Вопрос по заданию", detail: "Напишите, на каком шаге возник вопрос. Школьные данные передаются ИИ только при включённом разрешении в профиле.", symbol: "waveform") }
                ForEach(store.data.chat) { message in SectionBlock { Text(message.role == "user" ? "ВЫ" : message.role == "local" ? "НА УСТРОЙСТВЕ" : "SYNAPSE").font(.synapse(10)).foregroundStyle(.secondary); Text(message.content).font(.synapse(15, .medium)).textSelection(.enabled) }.id(message.id).motionRow(.chat, 0) }
                if store.aiBusy { ProgressView("Ждём ответ…").motionRow(.chat, 0) }
            }.padding(24).motionStage(.chat) }.onChange(of: store.data.chat.count) { _, _ in if let id = store.data.chat.last?.id { reader.scrollTo(id, anchor: .bottom) } }
        } }.onAppear { if !store.chatDraft.isEmpty { prompt = store.chatDraft; store.chatDraft = "" } }.confirmationDialog("Удалить переписку?", isPresented: $clear) { Button("Удалить", role: .destructive) { store.data.chat = []; store.save() } }.navigationTitle("Ассистент").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { HStack(alignment: .bottom) { TextField("Вопрос по заданию", text: $prompt, axis: .vertical).lineLimit(1...5); Button { AudioManager.shared.play("aiSend"); let text = prompt; prompt = ""; Task { await store.chat(text) } } label: { Image(systemName: "arrow.up.circle.fill").font(.title) }.disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.aiBusy) }.padding().background(.ultraThinMaterial).motionRow(.chat, 2) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("Подготовка к контрольной") { prompt = "Помоги подготовиться к контрольной: сначала спроси предмет и темы, затем составь план и дай задания для самопроверки." }; Button("Подготовка к ОГЭ") { prompt = "Помоги подготовиться к ОГЭ. Сначала узнай предмет, текущий уровень и срок. Не выдумывай официальный вариант экзамена." }; Button("Очистить историю", role: .destructive) { clear = true } } label: { Image(systemName: "ellipsis.circle") } } }
    }
}
