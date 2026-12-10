import SwiftUI

struct PlanView: View {
    @EnvironmentObject var store: AppStore
    @State private var addBlock = false
    @State private var title = "Зал"
    @State private var start = Date().addingTimeInterval(3600)
    @State private var end = Date().addingTimeInterval(7200)
    var body: some View {
        Screen {
            GlowTitle(text: "Время\nдля всего.")
            Text("Учёба автоматически обходит личные блоки. Между заданиями — 5 минут отдыха.").font(.synapse(13)).foregroundStyle(.secondary)
            ForEach(store.plan) { item in NavigationLink { if let id = item.homeworkID { HomeworkDetail(id: id) } } label: { GlassCard { HStack { Text(item.start, style: .time); Text("–"); Text(item.end, style: .time) }.font(.synapse(12)).foregroundStyle(.secondary); Text(item.title).font(.synapse(21, .bold)) } }.buttonStyle(.plain) }
            Text("Личное время").font(.synapse(20, .bold))
            ForEach(store.data.personal.sorted { $0.start < $1.start }) { b in GlassCard { Text(b.title).font(.synapse(19, .bold)); Text("\(b.start.formatted()) — \(b.end.formatted(date: .omitted, time: .shortened))").font(.synapse(12)); Button("Убрать", role: .destructive) { store.data.personal.removeAll { $0.id == b.id }; store.save() } } }
            Button("Добавить зал, монтаж или отдых", systemImage: "plus") { addBlock = true }
            PrimaryButton(title: "Отправить план в календарь", symbol: "calendar.badge.plus") { Task { do { let n = try await SystemServices.exportPlan(store.plan, calendarID: store.data.preferences.calendarID); store.notice = "В календарь добавлено или обновлено \(n) событий" } catch { store.notice = error.localizedDescription } } }
            NavigationLink("Выбрать календарь", destination: CalendarSettingsView())
        }.navigationTitle("План дня").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $addBlock) { NavigationStack { Form { TextField("Название", text: $title); DatePicker("С", selection: $start); DatePicker("До", selection: $end) }.navigationTitle("Личное время").toolbar { Button("Добавить") { store.data.personal.append(PersonalBlock(title: title, start: start, end: end)); store.save(); addBlock = false }.disabled(title.isEmpty || end <= start); Button("Отмена") { addBlock = false } } } }
    }
}
struct ChatView: View {
    @EnvironmentObject var store: AppStore
    @State private var prompt = ""
    var body: some View {
        ZStack { Atmosphere(); ScrollViewReader { reader in
            ScrollView { LazyVStack(alignment: .leading, spacing: 16) {
                if store.data.chat.isEmpty { EmptyCard(title: "На связи", detail: "Могу объяснить тему, составить план или помочь подготовиться к ОГЭ. Школьные данные передаются ИИ только при включённом разрешении в профиле.", symbol: "waveform") }
                ForEach(store.data.chat) { message in GlassCard { Text(message.role == "user" ? "ТЫ" : "SYNAPSE").font(.synapse(10)).foregroundStyle(.secondary); Text(message.content).font(.synapse(15, .medium)).textSelection(.enabled) }.id(message.id) }
                if store.aiBusy { ProgressView("Думаю…") }
            }.padding(24) }.onChange(of: store.data.chat.count) { _, _ in if let id = store.data.chat.last?.id { reader.scrollTo(id, anchor: .bottom) } }
        } }.navigationTitle("SYNAPSE AI").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { HStack(alignment: .bottom) { TextField("Спроси что угодно…", text: $prompt, axis: .vertical).lineLimit(1...5); Button { let text = prompt; prompt = ""; Task { await store.chat(text) } } label: { Image(systemName: "arrow.up.circle.fill").font(.title) }.disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.aiBusy) }.padding().background(.ultraThinMaterial) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Menu { Button("Подготовка к контрольной") { prompt = "Помоги подготовиться к контрольной: сначала спроси предмет и темы, затем составь план и дай задания для самопроверки." }; Button("Подготовка к ОГЭ") { prompt = "Помоги подготовиться к ОГЭ. Сначала узнай предмет, текущий уровень и срок. Не выдумывай официальный вариант экзамена." }; Button("Очистить историю", role: .destructive) { store.data.chat = []; store.save() } } label: { Image(systemName: "ellipsis.circle") } } }
    }
}
