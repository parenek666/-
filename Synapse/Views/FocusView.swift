import SwiftUI

struct FocusView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var stop = false
    @State private var goal = ""
    var body: some View {
        NavigationStack {
            if let session = store.data.focus {
                let task = store.data.homework.first { $0.id == session.homeworkID }
                Screen(.focus) {
                    HStack {
                        Kicker(session.rest ? "Перерыв" : "Концентрация")
                        Spacer()
                        Button("Свернуть", systemImage: "chevron.down") { dismiss() }
                    }
                    GlowTitle(text: session.rest ? "Пауза" : task?.subject ?? "Фокус", size: 33)
                    if let task { Text(task.text).font(.body).textSelection(.enabled) }
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        let left = session.left(at: tick.date)
                        VStack(alignment: .leading, spacing: 15) {
                            Counter(seconds: left).onChange(of: left) { before, after in if before > 0 && after == 0 { AudioManager.shared.play("alarm") } }.frame(maxWidth: .infinity).motionRow(.focus, 2).motionPulse(session.deadline == nil)
                            MinuteScale(fraction: 1 - Double(left) / Double(max(1, session.duration)))
                            if left == 0 { MotionText(text: "Время вышло", style: .wave).font(.title2.bold()) }
                            else {
                                if let deadline = session.deadline {
                                    HStack { Text("До"); Text(deadline, style: .time) }.foregroundStyle(.secondary)
                                }
                                PrimaryButton(title: session.deadline == nil ? "Продолжить" : "Пауза", symbol: session.deadline == nil ? "play.fill" : "pause.fill") {
                                    AudioManager.shared.play(session.deadline == nil ? "start" : "pause"); store.data.focus?.toggle(at: Date()); store.save()
                                }
                            }
                        }
                    }
                    if !session.rest {
                        TextField("Что успеть за это время", text: $goal, axis: .vertical)
                            .padding(.vertical, 10).onChange(of: goal) { _, value in store.data.focus?.goal = value }
                        Divider()
                        if let task {
                            ForEach(store.data.materials.filter { task.sourceIDs.contains($0.id) }) { m in
                                NavigationLink(m.title) { MaterialDetail(id: m.id) }
                            }
                            Button("Задание выполнено", systemImage: "checkmark.circle") { AudioManager.shared.play("check"); store.endFocus(done: true); dismiss() }
                        }
                        Button("Перерыв на 5 минут", systemImage: "cup.and.saucer") {
                            store.endFocus(); store.startFocus(task, minutes: 5, rest: true)
                        }
                    } else {
                        Button("Ещё 10 минут работы", systemImage: "play") {
                            store.endFocus(); store.startFocus(task, minutes: 10)
                        }
                    }
                    Button("Завершить сеанс", role: .destructive) { stop = true }
                }.onAppear { goal = session.goal }
                .confirmationDialog("Остановить таймер и сохранить время?", isPresented: $stop) {
                    Button("Завершить", role: .destructive) { store.endFocus(); dismiss() }
                }
            } else {
                Screen(.focus) {
                    HStack {
                        GlowTitle(text: "Фокус")
                        CrystalArt(index: 5, p: store.data.preferences).frame(width: 86, height: 86)
                    }
                    PrimaryButton(title: "Начать с 5 минут") { store.startFocus(store.pending.first, minutes: 5) }
                    Button("Закрыть") { dismiss() }
                }
            }
        }.onDisappear { store.save() }
    }
}

struct CommandView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var selectedTaskID: String?
    @State private var selectedMaterialID: String?
    @State private var add = false
    @State private var reminder = false
    @State private var when = Date().addingTimeInterval(3600)
    @State private var error: String?
    func matches(_ s: String) -> Bool { !query.isEmpty && s.localizedCaseInsensitiveContains(query) }
    var body: some View {
        NavigationStack {
            Screen(.commands) {
                HStack { MotionText(text: "Команды", style: .ink).font(.caption.bold()); Spacer(); Button("Закрыть") { dismiss() } }
                TextField("Найти, открыть, начать…", text: $query).font(.title2.bold()).submitLabel(.go)
                    .onSubmit { execute() }.padding(.vertical, 10)
                Divider()
                if !query.isEmpty {
                    ForEach(store.data.homework.filter { matches($0.text + " " + $0.subject) }.prefix(8)) { h in
                        Button { selectedTaskID = h.id } label: { Label(h.subject + " · " + h.text, systemImage: "checklist").lineLimit(2) }
                    }
                    ForEach(store.data.materials.filter { matches($0.title + " " + $0.subject + " " + $0.text) }.prefix(8)) { m in
                        Button(m.title, systemImage: "doc") { selectedMaterialID = m.id }
                    }
                    ForEach(store.effectiveLessons.filter { $0.end > Date() && matches($0.subject) }.prefix(4)) { l in
                        HStack { Text(l.subject); Spacer(); Text(l.start, style: .date); Text(l.start, style: .time) }
                    }
                    if let action = LocalAction.match(query) {
                        PrimaryButton(title: action.title) { execute() }
                    }
                }
                HStack {
                    Button("Задание", systemImage: "plus") { add = true }
                    Spacer()
                    Button("Фото", systemImage: "camera") { store.afterCommand = 5; dismiss() }
                    Spacer()
                    Button("План", systemImage: "clock") { store.afterCommand = 6; dismiss() }
                }.frame(minHeight: 44)
                Button("Напомнить", systemImage: "bell") { reminder.toggle() }.motionPulse(reminder)
                if reminder {
                    TextField("О чём напомнить", text: $query)
                    DatePicker("Когда", selection: $when, in: Date()...).motionRow(.commands, 1)
                    Button("Создать уведомление") {
                        Task {
                            do {
                                try await SystemServices.remind(query, at: when)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }.disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let error { Text(error).foregroundStyle(.red) }
                }
                Button(store.data.focus == nil ? "Фокус на 5 минут" : "К таймеру", systemImage: "timer") { store.afterCommand = 7; dismiss() }
                Button("Спросить ассистента", systemImage: "bubble.left") { store.chatDraft = query; store.afterCommand = 8; dismiss() }
                ForEach(Destination.allCases) { tab in
                    Button(tab.name, systemImage: tab.glyph) { store.tab = tab.id; dismiss() }.motionRow(.commands, tab.id + 1)
                }
            }.navigationDestination(item: $selectedTaskID) { id in HomeworkDetail(id: id) }
            .navigationDestination(item: $selectedMaterialID) { id in MaterialDetail(id: id) }
            .sheet(isPresented: $add) { NavigationStack { HomeworkEditor(initialText: query) } }
        }
    }
    func execute() {
        guard let action = LocalAction.match(query) else { return }
        switch action {
        case .schedule: store.tab = 4
        case .home: store.tab = 0
        case .work: store.tab = 1
        case .focus(let minutes): store.afterCommand = minutes == 10 ? 9 : 7
        case .plan: store.afterCommand = 6
        case .photo: store.afterCommand = 5
        case .reminder: reminder = true; return
        }
        dismiss()
    }
}
enum LocalAction: Equatable {
    case schedule, home, work, plan, photo, reminder, focus(Int)
    var title: String {
        switch self {
        case .schedule: return "Показать расписание"
        case .home: return "Обзор дня"
        case .work: return "Показать задания"
        case .plan: return "Открыть план"
        case .photo: return "Добавить фото"
        case .reminder: return "Указать время напоминания"
        case .focus(let n): return "Фокус · \(n) мин"
        }
    }
    static func match(_ query: String) -> LocalAction? {
        let q = query.lowercased()
        if q.contains("напом") { return .reminder }
        if q.contains("урок") || q.contains("расписан") { return .schedule }
        if q.contains("задани") || q.contains("дз") { return .work }
        if q.contains("план") { return .plan }
        if q.contains("фото") { return .photo }
        if q.contains("обзор") || q.contains("главн") { return .home }
        if q.contains("фокус") || q.contains("таймер") { return .focus(q.contains("10") ? 10 : 5) }
        return nil
    }
}
