import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject var store: AppStore
    @State private var day = Date()
    @State private var add = false
    var lessons: [Lesson] {
        let cal = SchoolClock.calendar(store.data.preferences.timeZoneID)
        return store.effectiveLessons.filter { cal.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
    }
    var body: some View {
        Screen {
            GlowTitle(text: "Твой день\nпо порядку.")
            DatePicker("Дата", selection: $day, displayedComponents: .date).datePickerStyle(.compact)
            if lessons.isEmpty { EmptyCard(title: "Уроков пока нет", detail: "Добавь урок вручную или распознай расписание из исходников.", symbol: "calendar") }
            ForEach(lessons) { l in
                GlassCard { HStack(alignment: .firstTextBaseline) { Text(l.start, style: .time).font(.synapse(21, .bold)); Text(l.subject).font(.synapse(20, .bold)); Spacer() }; Text("До \(l.end.formatted(date: .omitted, time: .shortened)) · каб. \(l.room)").font(.synapse(12)).foregroundStyle(.secondary); Text(l.teacher).font(.synapse(12)); HStack { Text(l.origin).font(.synapse(10)).foregroundStyle(.secondary); Spacer(); Button(role: .destructive) { store.data.lessons.removeAll { $0.id == l.id }; store.save() } label: { Image(systemName: "trash") } } }
            }
            PrimaryButton(title: "Добавить урок", symbol: "plus") { add = true }
            NavigationLink("Подключить СГО 73", destination: SGOSettingsView())
            Text("Часовой пояс расписания: \(store.data.preferences.timeZoneID)").font(.synapse(11)).foregroundStyle(.secondary)
        }.navigationTitle("Расписание").navigationBarTitleDisplayMode(.inline).sheet(isPresented: $add) { NavigationStack { LessonEditor(day: day) } }.refreshable { await store.syncSchool() }
    }
}
struct LessonEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var day: Date
    @State private var subject = ""
    @State private var room = ""
    @State private var teacher = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(2700)
    var body: some View {
        Form { TextField("Предмет", text: $subject); DatePicker("Начало", selection: $start); DatePicker("Конец", selection: $end); TextField("Кабинет", text: $room); TextField("Учитель", text: $teacher) }
            .navigationTitle("Новый урок").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена", systemImage: "xmark") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Сохранить", systemImage: "checkmark") { store.data.lessons.append(Lesson(id: UUID().uuidString, subject: subject, start: start, end: end, room: room, teacher: teacher, origin: "Вручную")); store.save(); dismiss() }.disabled(subject.isEmpty || end <= start) } }
            .onAppear { let c = SchoolClock.calendar(store.data.preferences.timeZoneID); start = c.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day; end = start.addingTimeInterval(2700) }
    }
}
struct ScheduleReview: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var payload: SchedulePayload
    @State private var accepted: Set<Int> = []
    @State private var error: String?
    var body: some View {
        List {
            Section("Проверь распознавание") { ForEach(payload.questions ?? [], id: \.self) { Text($0).foregroundStyle(.orange) } }
            ForEach(Array(payload.lessons.enumerated()), id: \.offset) { i, l in Button { if accepted.contains(i) { accepted.remove(i) } else { accepted.insert(i) } } label: { HStack { VStack(alignment: .leading) { Text(l.subject); Text("\(l.date) \(l.start)–\(l.end) · \(l.room ?? "")").font(.caption) }; Spacer(); if accepted.contains(i) { Image(systemName: "checkmark") } } } }
            if let error { Text(error).foregroundStyle(.red) }
            Button("Сохранить выбранные") {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: store.data.preferences.timeZoneID); f.dateFormat = "yyyy-MM-dd HH:mm"
                var additions: [Lesson] = []
                for i in accepted.sorted() {
                    let r = payload.lessons[i]
                    guard let a = f.date(from: r.date + " " + r.start), let b = f.date(from: r.date + " " + r.end), b > a else { error = "Неверная дата или время в \(r.subject). Исправь исходный текст и распознай снова."; return }
                    let id = "photo-\(r.date)-\(r.start)-\(r.subject)"
                    additions.append(Lesson(id: id, subject: r.subject, start: a, end: b, room: r.room ?? "", teacher: r.teacher ?? "", origin: "Фото · подтверждено"))
                }
                let ids = Set(additions.map(\.id)); store.data.lessons.removeAll { ids.contains($0.id) }; store.data.lessons.append(contentsOf: additions); store.save(); dismiss()
            }.disabled(accepted.isEmpty)
        }.navigationTitle("Подтверди расписание").toolbar { Button("Закрыть") { dismiss() } }.onAppear { accepted = Set(payload.lessons.indices) }
    }
}
