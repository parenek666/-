import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject var store: AppStore
    @State private var day = Date()
    @State private var add = false
    @State private var deleting: Lesson?
    @State private var base = false
    @State private var edit: Lesson?
    var cal: Calendar { SchoolClock.calendar(store.data.preferences.timeZoneID) }
    var lessons: [Lesson] {
        let all = base ? store.data.lessons.filter { $0.origin == "СГО 73" } : store.effectiveLessons
        return all.filter { cal.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
    }
    var body: some View {
        let p = store.data.preferences
        Screen(.calendar) {
            Masthead(name: "Расписание")
            HStack {
                Button("Назад", systemImage: "chevron.left") { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }.labelStyle(.iconOnly).frame(width: 44, height: 44)
                Spacer()
                DatePicker("Дата", selection: $day, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
                Spacer()
                Button("Дальше", systemImage: "chevron.right") { day = cal.date(byAdding: .day, value: 1, to: day) ?? day }.labelStyle(.iconOnly).frame(width: 44, height: 44)
            }
            Text(day, format: .dateTime.weekday(.wide)).font(.synapse(33, .bold)).textCase(.lowercase).motionUpdate(day).motionRow(.calendar, 1)
            if store.data.lessons.contains(where: { cal.isDate($0.start, inSameDayAs: day) && $0.origin == "Фото · подтверждено" }) {
                Picker("Сравнение", selection: $base) { Text("С изменениями").tag(false); Text("По СГО").tag(true) }.pickerStyle(.segmented)
            }
            if lessons.isEmpty { EmptyCard(title: "Нет данных", detail: "Выберите другую дату или добавьте урок.", symbol: "calendar") }
            TimelineView(.everyMinute) { tick in
                VStack(spacing: 0) {
                    ForEach(Array(lessons.enumerated()), id: \.element.id) { rank, l in
                        let active = l.start <= tick.date && tick.date < l.end
                        let ended = l.end <= tick.date
                        let homework = store.data.homework.filter { h in h.lessonID == l.id || (h.subject.caseInsensitiveCompare(l.subject) == .orderedSame && h.state != .done) }
                        HStack(alignment: .top, spacing: 13) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l.start, style: .time).font(.subheadline.bold())
                                Text(l.end, style: .time).font(.caption).foregroundStyle(.secondary)
                            }.monospacedDigit().frame(minWidth: 49, alignment: .leading)
                            Rectangle().fill(active ? p.accent : .secondary.opacity(0.28)).frame(width: active ? 3 : 1)
                                .overlay(alignment: .top) { Circle().fill(active ? p.accent : p.paper).overlay(Circle().stroke(active ? p.accent : Color.secondary, lineWidth: 1)).frame(width: 9, height: 9) }
                            VStack(alignment: .leading, spacing: 7) {
                                Text(l.subject).font(.synapse(21, .bold)).foregroundStyle(active ? p.accent : Color.primary)
                                if !l.room.isEmpty || !l.teacher.isEmpty {
                                    Text([l.room.isEmpty ? "" : "Каб. " + l.room, l.teacher].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline)
                                }
                                if active { HStack { Text("До звонка"); Text(l.end, style: .timer).monospacedDigit() }.foregroundStyle(p.accent) }
                                if !active, !ended, cal.isDateInToday(day), SchoolClock.next(lessons, at: tick.date)?.id == l.id {
                                    HStack { Text("До начала"); Text(l.start, style: .timer) }.font(.caption)
                                }
                                Text((ended ? "Прошёл · " : "") + l.origin).font(.caption).foregroundStyle(.secondary)
                                ForEach(homework.prefix(2)) { h in NavigationLink { HomeworkDetail(id: h.id) } label: { Text(h.text).lineLimit(2).font(.caption) } }
                            }.padding(.bottom, 25).frame(maxWidth: .infinity, alignment: .leading)
                            if !base {
                                Menu {
                                    if l.origin != "СГО 73" { Button("Изменить") { edit = l } }
                                    Button("Удалить", role: .destructive) { deleting = l }
                                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }.accessibilityLabel("Действия с уроком")
                            }
                        }.opacity(ended ? 0.82 : 1).motionRow(.calendar, rank + 1).motionUpdate(active)
                    }
                }
            }
            PrimaryButton(title: "Добавить урок", symbol: "plus") { add = true }
            Button("Распознать фото", systemImage: "camera") { store.showCapture = true }
            if let history = store.data.lessonChanges, !history.isEmpty {
                DisclosureGroup("История изменений") {
                    ForEach(history) { entry in
                        SectionBlock {
                            Text(entry.time, style: .date).font(.caption)
                            ForEach(entry.before) { l in Text("− \(l.subject) · \(l.start.formatted()) · \(l.room)").strikethrough() }
                            ForEach(entry.after) { l in Text("+ \(l.subject) · \(l.start.formatted()) · \(l.room)") }
                        }.font(.footnote)
                    }
                }
            }
            NavigationLink("Сетевой город", destination: SGOSettingsView())
            Text("СГО · " + (store.data.school.lastSync?.formatted() ?? "нет обновлений") + "\n" + p.timeZoneID).font(.caption).foregroundStyle(.secondary)
        }.onChange(of: day) { _, _ in base = false }
        .sheet(isPresented: $add) { NavigationStack { LessonEditor(day: day) } }
        .sheet(item: $edit) { l in NavigationStack { LessonEditor(day: day, existing: l) } }
        .confirmationDialog("Удалить урок?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { l in
            Button("Удалить", role: .destructive) {
                let prior = store.effectiveLessons
                store.data.lessons.removeAll { $0.id == l.id }; store.recordChanges(from: prior); store.save()
            }
        }.refreshable { if Vault.read("sgo-at") != nil { await store.syncSchool() } }
    }
}
struct LessonEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var day: Date
    var existing: Lesson? = nil
    @State private var subject = ""
    @State private var room = ""
    @State private var teacher = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(2700)
    var body: some View {
        Form {
            TextField("Предмет", text: $subject)
            DatePicker("Начало", selection: $start)
            DatePicker("Конец", selection: $end)
            TextField("Кабинет", text: $room)
            TextField("Учитель", text: $teacher)
        }.motionStage(.editor).navigationTitle(existing == nil ? "Новый урок" : "Изменить урок")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    let before = store.effectiveLessons
                    let l = Lesson(id: existing?.id ?? UUID().uuidString, subject: subject, start: start, end: end, room: room, teacher: teacher, origin: existing?.origin ?? "Вручную")
                    store.data.lessons.removeAll { $0.id == l.id }; store.data.lessons.append(l)
                    store.recordChanges(from: before); store.save(); dismiss()
                }.disabled(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || end <= start)
            }
        }.onAppear {
            let c = SchoolClock.calendar(store.data.preferences.timeZoneID)
            if let l = existing { subject = l.subject; teacher = l.teacher; room = l.room; start = l.start; end = l.end }
            else { start = c.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day; end = start.addingTimeInterval(2700) }
        }
    }
}
struct ScheduleReview: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State var payload: SchedulePayload
    @State private var omitted = Set<Int>()
    @State private var error: String?
    var body: some View {
        List {
            ForEach(payload.questions ?? [], id: \.self) { Text($0).foregroundStyle(.orange) }
            ForEach(payload.lessons.indices, id: \.self) { i in
                Section {
                    Toggle("Включить урок", isOn: Binding(get: { !omitted.contains(i) }, set: { if $0 { omitted.remove(i) } else { omitted.insert(i) } }))
                    if !omitted.contains(i) {
                        TextField("Предмет", text: $payload.lessons[i].subject)
                        TextField("ГГГГ-ММ-ДД", text: $payload.lessons[i].date)
                        HStack { TextField("ЧЧ:ММ", text: $payload.lessons[i].start); Text("–"); TextField("ЧЧ:ММ", text: $payload.lessons[i].end) }
                        TextField("Кабинет", text: Binding(get: { payload.lessons[i].room ?? "" }, set: { payload.lessons[i].room = $0 }))
                        TextField("Преподаватель", text: Binding(get: { payload.lessons[i].teacher ?? "" }, set: { payload.lessons[i].teacher = $0 }))
                    }
                }
            }
            Button("Ещё урок") { let day = payload.lessons.last?.date ?? ""; payload.lessons.append(.init(subject: "", date: day, start: "", end: "")) }
            if let error { Text(error).foregroundStyle(.red) }
            Text("Подтверждённое фото заменяет отображение СГО за выбранный день. Проверьте, что все уроки на месте.").font(.footnote)
            Button("Сохранить выбранные") { save() }.disabled(omitted.count == payload.lessons.count)
        }.motionStage(.material).navigationTitle("Проверка фото").toolbar { Button("Закрыть") { dismiss() } }
    }
    func save() {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: store.data.preferences.timeZoneID); f.dateFormat = "yyyy-MM-dd HH:mm"
        var additions: [Lesson] = []
        for i in payload.lessons.indices where !omitted.contains(i) {
            let r = payload.lessons[i]
            guard !r.subject.isEmpty, let a = f.date(from: r.date + " " + r.start), let b = f.date(from: r.date + " " + r.end), b > a, !additions.contains(where: { $0.start < b && a < $0.end }) else {
                error = "Проверьте предмет, дату, время и пересечения в строке \(i + 1)."; return
            }
            additions.append(Lesson(id: "photo-\(r.date)-\(r.start)-\(r.subject)", subject: r.subject, start: a, end: b, room: r.room ?? "", teacher: r.teacher ?? "", origin: "Фото · подтверждено"))
        }
        let cal = SchoolClock.calendar(store.data.preferences.timeZoneID)
        let days = Set(additions.map { cal.startOfDay(for: $0.start) })
        let before = store.effectiveLessons
        store.data.lessons.removeAll { $0.origin == "Фото · подтверждено" && days.contains(cal.startOfDay(for: $0.start)) }
        store.data.lessons.append(contentsOf: additions)
        store.recordChanges(from: before); store.save(); dismiss()
    }
}
