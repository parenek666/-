import SwiftUI
import EventKit
import UniformTypeIdentifiers

struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @State private var exportURL: URL?
    @State private var restore = false
    @State private var restoreURL: URL?
    @State private var confirmRestore = false
    @State private var folder = false
    @State private var autoFolder = false
    @State private var restoreFolder = false
    var body: some View {
        Screen(.profile) {
            GlowTitle(text: store.data.preferences.name.isEmpty ? "Настройки" : store.data.preferences.name)
            Button {
                store.setDiary(!store.data.preferences.diary)
            } label: {
                if store.data.preferences.diary {
                    Label("Вернуть главный экран", systemImage: "circle.hexagongrid")
                } else {
                    Label("СГО · нижние вкладки", systemImage: "rectangle.bottomthird.inset.filled")
                }
            }
            NavigationLink { ThemeSettingsView() } label: { SectionBlock { Label("Внешний вид", systemImage: "paintpalette").font(.synapse(20, .bold)); Text("\(store.data.preferences.theme.rawValue) · \(store.data.preferences.form.rawValue)").font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(InkPress()).motionRow(.profile, 1)
            NavigationLink { AISettingsView() } label: { SectionBlock { Label("Искусственный интеллект", systemImage: "sparkles").font(.synapse(20, .bold)); Text("\(store.tokensToday) / \(store.data.preferences.dailyTokenLimit) токенов сегодня").font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(InkPress()).motionRow(.profile, 2)
            NavigationLink { SGOSettingsView() } label: { SectionBlock { Label("СГО 73", systemImage: "building.2").font(.synapse(20, .bold)); Text(store.data.school.message).font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(InkPress()).motionRow(.profile, 3)
            NavigationLink("Автоматизация и уведомления", destination: AutomationSettingsView())
            NavigationLink("Календарь и личное время", destination: CalendarSettingsView())
            SectionBlock {
                Text("Хранение и резервные копии").font(.synapse(19, .bold))
                Text("Файлы и база хранятся на iPhone, ключи — в Связке ключей. Для копии можно выбрать папку в iCloud Drive.").font(.synapse(12)).foregroundStyle(.secondary)
                Button("Скопировать в iCloud Drive / папку", systemImage: "icloud.and.arrow.up") { folder = true }
                Button("Выбрать папку автокопии", systemImage: "folder.badge.gearshape") { autoFolder = true }
                Toggle("Автокопия после изменений", isOn: $store.data.preferences.cloudBackup).onChange(of: store.data.preferences.cloudBackup) { _, _ in store.save() }
                if !store.backupStatus.isEmpty { Text(store.backupStatus).font(.caption) }
                Button("Восстановить папку с файлами", systemImage: "folder") { restoreFolder = true }
                Button("Экспортировать базу JSON", systemImage: "square.and.arrow.up") { do { exportURL = try Disk.export(store.data) } catch { store.notice = error.localizedDescription } }
                if let exportURL { ShareLink("Поделиться резервной копией", item: exportURL) }
                Button("Восстановить базу JSON", systemImage: "arrow.clockwise") { restore = true }
                Text("Экспорт базы не включает ключи, сессию СГО и сами файлы. Копия в папку включает оригиналы.").font(.synapse(11)).foregroundStyle(.secondary)
            }
            Button("Повторить первый запуск") { store.updatePreferences { $0.onboarded = false } }
            Text("СГО подключается через школьный портал. При выходе из учётной записи авторизуйтесь снова.").font(.synapse(11)).foregroundStyle(.secondary)
        }.navigationTitle("Профиль").navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $restore, allowedContentTypes: [.json]) { result in do { restoreURL = try result.get(); confirmRestore = true } catch { store.notice = error.localizedDescription } }
            .confirmationDialog("Заменить текущую базу выбранной копией?", isPresented: $confirmRestore) { Button("Восстановить", role: .destructive) { do { if let restoreURL { try store.restore(restoreURL) } } catch { store.notice = error.localizedDescription } } }
            .fileImporter(isPresented: $folder, allowedContentTypes: [.folder]) { result in
                do {
                    let url = try result.get(); let granted = url.startAccessingSecurityScopedResource(); defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    let dest = url.appendingPathComponent("SYNAPSE-" + ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-"), isDirectory: true)
                    try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
                    try JSONEncoder().encode(store.data).write(to: dest.appendingPathComponent("data.json"), options: .atomic)
                    for m in store.data.materials { if let source = Disk.materialURL(m), let filename = m.filename, FileManager.default.fileExists(atPath: source.path) { try FileManager.default.copyItem(at: source, to: dest.appendingPathComponent(filename)) } }
                    store.notice = "Резервная копия базы и файлов сохранена. iCloud загрузит её при доступной сети."
                } catch { store.notice = error.localizedDescription }
            }
            .fileImporter(isPresented: $autoFolder, allowedContentTypes: [.folder]) { result in
                do { try CloudBackup.selectFolder(result.get()); store.updatePreferences { $0.cloudBackup = true }; store.notice = "Автокопия включена. Если выбрана папка iCloud Drive, загрузку в облако выполняет iOS." }
                catch { store.notice = error.localizedDescription }
            }
            .fileImporter(isPresented: $restoreFolder, allowedContentTypes: [.folder]) { result in
                do {
                    let recovered = try CloudBackup.restoreFolder(result.get())
                    _ = try Disk.export(store.data); try store.restoreSnapshot(recovered); store.notice = "База и файлы восстановлены. Подключи СГО и ИИ заново при необходимости."
                } catch { store.notice = error.localizedDescription }
            }
    }
}
struct ThemeSettingsView: View {
    @AppStorage("synapse.audio.on") private var audioOn = true
    @AppStorage("synapse.audio.level") private var volume = 0.43
    func flag(_ path: WritableKeyPath<Preferences, Bool?>, fallback: Bool = false) -> Binding<Bool> {
        Binding(get: { store.data.preferences[keyPath: path] ?? fallback }, set: { store.data.preferences[keyPath: path] = $0 })
    }
    @EnvironmentObject var store: AppStore
    var body: some View {
        ZStack { Atmosphere(); Form {
            Section {
                Toggle("Звуки интерфейса", isOn: Binding(get: { audioOn }, set: { on in
                    AudioManager.shared.update(on, volume: on && volume == 0 ? 0.43 : volume)
                    if on { AudioManager.shared.play("switchOn") }
                })).toggleStyle(.switch)
                HStack {
                    Image(systemName: "speaker.wave.1")
                    Slider(value: Binding(get: { volume }, set: { value in
                        AudioManager.shared.update(value > 0, volume: value)
                    }), in: 0...1, onEditingChanged: { editing in
                        if !editing { AudioManager.shared.play("select") }
                    }).accessibilityLabel("Громкость эффектов")
                    Text(volume.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                }
                ThemeRail()
                Counter(seconds: 18 * 60 + 42).frame(maxWidth: .infinity, alignment: .leading).background { Fold(p: store.data.preferences) }
            }.listRowBackground(Color.clear)
            Section("Тема") {
                Picker("Палитра разделов", selection: Binding(get: { store.data.preferences.theme }, set: { v in store.updatePreferences { $0.apply(v) } })) { ForEach(ThemePreset.allCases) { Text($0.rawValue).tag($0) } }
                Picker("Форма фона", selection: $store.data.preferences.form) { ForEach(BackgroundForm.allCases) { Text($0.rawValue).tag($0) } }
                TextField("Основной цвет HEX", text: $store.data.preferences.primaryHex).textInputAutocapitalization(.characters)
                TextField("Второй цвет HEX", text: $store.data.preferences.secondaryHex).textInputAutocapitalization(.characters)
                Text("Сила фонового света"); Slider(value: $store.data.preferences.atmosphere, in: 0...1)
                Text("Deep glow текста"); Slider(value: $store.data.preferences.textGlow, in: 0...1)
            }
            Section("Интерфейс") {
                Picker("Кнопка добавления", selection: $store.data.preferences.layout) { ForEach(CaptureLayout.allCases) { Text($0.rawValue).tag($0) } }
                Toggle("Жирные заголовки", isOn: $store.data.preferences.boldText)
                Toggle("Анимации переходов", isOn: $store.data.preferences.motion)
                Toggle("Экономичный режим", isOn: flag(\.economy))
                Toggle("Компактные интервалы", isOn: flag(\.compact))
                Toggle("Технические цифры", isOn: flag(\.dialDigits))
                Toggle("Сначала задания после уроков", isOn: flag(\.homeWorkFirst, fallback: true))
                Picker("Отклик", selection: Binding(get: { store.data.preferences.haptics ?? 1 }, set: { store.data.preferences.haptics = $0 })) {
                    Text("Нет").tag(0); Text("Лёгкий").tag(1); Text("Средний").tag(2)
                }
            }
            Section("На главном экране") {
                ForEach([Destination.work, .schedule, .inbox]) { tab in
                    Toggle(tab.name, isOn: Binding(get: { store.data.preferences.visibleTabs?.contains(tab.id) ?? true }, set: { visible in
                        var ids = Set(store.data.preferences.visibleTabs ?? [1,2,4])
                        if visible { ids.insert(tab.id) } else { ids.remove(tab.id) }
                        store.data.preferences.visibleTabs = ids.sorted()
                    }))
                }
            }
            Section { Text("NOIR и MIST — минимализм. Цвета и форма фона не меняют данные. При включённом в iOS «Уменьшении движения» анимация отключается.").font(.caption).foregroundStyle(.secondary) }
        }.scrollContentBackground(.hidden) }.motionStage(.editor, index: 0).navigationTitle("Внешний вид").navigationBarTitleDisplayMode(.inline).onDisappear { store.save() }
    }
}
struct AISettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var key = ""
    @State private var showKey = false
    @State private var confirmKey = false
    @State private var testing = false
    @State private var subject = "Алгебра"
    @State private var instructions = ""
    @State private var level = "Школьный, объяснять по шагам"
    var body: some View {
        Form {
            Section("API · OpenAI-совместимый") {
                Button("Настроить TokenPlan", systemImage: "slider.horizontal.3") {
                    store.queuePause = "Проверьте подключение после смены провайдера."
                    store.data.preferences.apiBase = "https://tokenplan.su/v1"
                    store.data.preferences.model = "claude-sonnet-5-5"
                    store.data.preferences.fallbackModel = nil
                }
                TextField("HTTPS API base URL", text: $store.data.preferences.apiBase).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if showKey { TextField("API-ключ", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled() }
                else { SecureField("API-ключ", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled() }
                Toggle("Показать ключ", isOn: $showKey)
                TextField("Точный ID модели", text: $store.data.preferences.model).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Резервная модель", text: Binding(get: { store.data.preferences.backupID }, set: { store.data.preferences.fallbackModel = $0 })).textInputAutocapitalization(.never).autocorrectionDisabled()
                Text("Вторая модель у того же провайдера подхватит запрос при сбое. Оставьте поле пустым, чтобы отключить резерв.").font(.caption).foregroundStyle(.secondary)
                Text("Ключ отправляется только на указанный тобой API-адрес. Используй адрес своего провайдера и поддерживаемую модель Chat Completions.").font(.caption)
                Button("Сохранить ключ") { saveKey() }
                Button(testing ? "Проверяем…" : "Проверить подключение") {
                    guard saveKey() else { return }; testing = true
                    Task { defer { testing = false }; do {
                        let r = try await AIService.shared.complete(messages: [["role":"user", "content":"Ответь одним словом: подключено"]], preferences: store.data.preferences, usedToday: store.tokensToday)
                        store.data.usage.append(r.usage); store.save(); if store.automationEnabled { store.retryQueue() } else { store.queuePause = nil }; store.notice = "Отвечает " + r.usage.model + " · " + r.text
                    } catch { store.notice = error.localizedDescription } }
                }.disabled(testing || store.aiBusy)
                Button("Удалить ключ", role: .destructive) { confirmKey = true }
                    .confirmationDialog("Удалить API-ключ с устройства?", isPresented: $confirmKey) {
                        Button("Удалить", role: .destructive) { Vault.delete("ai-key"); key = "" }
                    }
            }
            Section("Контроль") {
                Toggle("Передавать задания и материалы провайдеру ИИ", isOn: $store.data.preferences.sendSchoolContext)
                    .onChange(of: store.data.preferences.sendSchoolContext) { _, allow in
                        if !allow { store.data.preferences.autoSolve = false; store.cancelSolution() }
                        store.save()
                    }
                Toggle("Краткие ответы", isOn: Binding(get: { store.data.preferences.shortAnswers ?? true }, set: { store.data.preferences.shortAnswers = $0 }))
                Stepper("Дневной лимит: \(store.data.preferences.dailyTokenLimit)", value: $store.data.preferences.dailyTokenLimit, in: 1000...200000, step: 1000)
                Text("Использовано сегодня: \(store.tokensToday). Это токены, не стоимость; цены зависят от провайдера.")
                AutomationControl()
            }
            Section("По предмету и учителю") {
                TextField("Предмет", text: $subject)
                TextField("Уровень ответа", text: $level, axis: .vertical)
                TextField("Требования учителя", text: $instructions, axis: .vertical).lineLimit(3...7)
                Button("Загрузить настройки предмета") { instructions = store.data.preferences.teacherInstructions[subject] ?? ""; level = store.data.preferences.subjectLevels[subject] ?? "Школьный, объяснять по шагам" }
                Button("Сохранить требования") { store.updatePreferences { $0.teacherInstructions[subject] = instructions; $0.subjectLevels[subject] = level } }
            }
            Section("Подробная статистика") { ForEach(store.data.usage.reversed()) { u in VStack(alignment: .leading) { Text(u.model); Text("\(u.date.formatted()) · вход \(u.input) · выход \(u.output)").font(.caption).foregroundStyle(.secondary) } } }
        }.motionStage(.editor, index: 1).navigationTitle("Искусственный интеллект").onAppear { key = Vault.read("ai-key") ?? "" }.onDisappear { store.save(); store.startAutomation() }
    }
    @discardableResult private func saveKey() -> Bool {
        do { let value = key.trimmingCharacters(in: .whitespacesAndNewlines); guard !value.isEmpty else { throw SynapseError.message("Вставь API-ключ") }; try Vault.save(value, key: "ai-key"); store.save(); return true }
        catch { store.notice = error.localizedDescription; return false }
    }
}
struct AutomationControl: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Toggle(isOn: Binding(get: { store.automationEnabled }, set: { enabled in
            if enabled { store.data.preferences.sendSchoolContext = true }
            store.data.preferences.autoSolve = enabled
            store.save()
            if enabled { store.retryQueue() } else { store.startAutomation() }
        })) {
            Text("Решать все ДЗ автоматически")
            Text("Задания и материалы будут отправляться выбранному провайдеру ИИ в пределах дневного лимита.").font(.caption)
        }
        if store.automationEnabled {
            if let message = store.queuePause { Text(message).font(.footnote).foregroundStyle(.secondary) }
            Button("Продолжить и повторить ошибки") { store.retryQueue() }.disabled(store.aiBusy)
        }
    }
}

struct SGOSettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var browser = false
    var body: some View {
        Form {
            Section("Сетевой город · Ульяновская область") {
                Text("sgo.cit73.ru").font(.headline)
                Text("Войдите на сайте через Госуслуги и откройте «Дневник». После обновления расписания окно закроется.")
                Button(store.data.school.requiresSignIn == true ? "Подтвердить вход" : "Войти через Госуслуги", systemImage: "person.badge.key") { browser = true }
                Button(store.busy ? "Синхронизация…" : "Обновить расписание и ДЗ", systemImage: "arrow.triangle.2.circlepath") { Task { await store.syncSchool() } }.disabled(store.busy)
                Text(store.data.school.message).font(.caption)
                if let date = store.data.school.lastSync { Text("Последняя синхронизация: " + date.formatted()).font(.caption) }
            }
            PrivacySettings()
            if store.students.count > 1 { Section("Ученик") { ForEach(store.students) { student in Button { store.data.school.studentID = student.id; store.save(); Task { await store.syncSchool() } } label: { HStack { Text(student.name); Spacer(); if store.data.school.studentID == student.id { Image(systemName: "checkmark") } } } } } }
            Section("Время") { TextField("Часовой пояс IANA", text: $store.data.preferences.timeZoneID).textInputAutocapitalization(.never); Button("Ульяновск · Europe/Ulyanovsk") { store.updatePreferences { $0.timeZoneID = "Europe/Ulyanovsk" } }; Text("Время СГО интерпретируется в выбранном часовом поясе. Проверь его перед первой синхронизацией.").font(.caption) }
            Section { Text("Это неофициальный клиент. Если Госуслуги запретят встроенный браузер или портал изменит API, потребуется обновление интеграции. Сохранённые уроки и ДЗ доступны без сети.").font(.caption); Button("Отключить СГО и удалить сессию", role: .destructive) { Task { await store.disconnectSchool() } } }
        }.motionStage(.editor, index: 2).navigationTitle("СГО 73").onDisappear { store.save() }
            .fullScreenCover(isPresented: $browser) { SchoolLogin() }
    }
}
struct AutomationSettingsView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Form {
            Section("Личное") { TextField("Твоё имя", text: $store.data.preferences.name); Stepper("Начинать проверку ДЗ в \(store.data.preferences.studyStartHour):00", value: $store.data.preferences.studyStartHour, in: 12...23) }
            Section("Автоматизация") { Picker("Запрашивать обновление", selection: $store.data.preferences.refreshMinutes) { Text("15 минут").tag(15); Text("30 минут").tag(30) }; Toggle("Готовить новое ДЗ сразу", isOn: $store.data.preferences.autoSolve); Text("В открытом приложении обновление выполняется по таймеру. В фоне iOS сама назначает время и может отложить проверку. Без действующей сессии СГО нужен повторный вход.").font(.caption) }
            Section("Уведомления") {
                Toggle("Утренний брифинг", isOn: $store.data.preferences.morningBrief)
                if store.data.preferences.morningBrief {
                    let cal = SchoolClock.calendar(store.data.preferences.timeZoneID)
                    DatePicker("Время брифинга", selection: Binding(get: {
                        let time = store.data.preferences.briefTime
                        return cal.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: Date()) ?? Date()
                    }, set: { date in
                        store.data.preferences.briefMinute = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
                    }), displayedComponents: .hourAndMinute)
                }
                Stepper("Общий дайджест в \(store.data.preferences.afterSchoolHour):00", value: $store.data.preferences.afterSchoolHour, in: 12...22)
                Button("Разрешить и сохранить уведомления") {
                    Task {
                        do {
                            let allowed = try await SystemServices.notifications()
                            if allowed { try await SystemServices.scheduleBriefs(store.data); store.notice = "Уведомления настроены" }
                            else { store.notice = "Уведомления отключены. Разреши их в настройках iPhone." }
                        } catch { store.notice = error.localizedDescription }
                    }
                }
            }
            Section("Экран блокировки / Dynamic Island") {
                Toggle("Обновлять Live Activity при открытом приложении", isOn: $store.data.preferences.liveActivities)
                Button("Показать текущий урок") { Task { do { store.updatePreferences { $0.liveActivities = true }; try await SystemServices.liveLesson(SchoolClock.current(store.effectiveLessons, at: Date()), next: SchoolClock.next(store.effectiveLessons, at: Date())) } catch { store.notice = error.localizedDescription } } }
                Text("Таймер идёт на экране блокировки даже после сворачивания. Для автоматической смены урока приложение должно получить время выполнения от iOS. Виджет «Фото» открывает добавление.").font(.caption)
            }
        }.motionStage(.editor, index: 0).navigationTitle("Автоматизация").onDisappear { store.save(); SystemServices.scheduleRefresh(minutes: store.data.preferences.refreshMinutes); store.startAutomation() }
    }
}
struct CalendarSettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var calendars: [EKCalendar] = []
    var body: some View {
        Form {
            Section { Text("Добавь аккаунт Google в Настройки iPhone → Календарь → Учётные записи. Здесь появятся его календари; SYNAPSE использует системную синхронизацию."); Button("Разрешить доступ и загрузить календари") { Task { do { calendars = try await SystemServices.calendars() } catch { store.notice = error.localizedDescription } } } }
            Section("Календарь для плана") { ForEach(calendars, id: \.calendarIdentifier) { c in Button { store.updatePreferences { $0.calendarID = c.calendarIdentifier } } label: { HStack { Text(c.title); Spacer(); if store.data.preferences.calendarID == c.calendarIdentifier { Image(systemName: "checkmark") } } } } }
            Section { Button("Учесть события выбранного календаря на сегодня") {
                guard let cal = calendars.first(where: { $0.calendarIdentifier == store.data.preferences.calendarID }) else { store.notice = "Сначала выбери календарь"; return }
                let c = SchoolClock.calendar(store.data.preferences.timeZoneID); let day = c.startOfDay(for: Date()); let end = c.date(byAdding: .day, value: 1, to: day)!
                let events = SystemServices.eventStore.events(matching: SystemServices.eventStore.predicateForEvents(withStart: day, end: end, calendars: [cal])).filter { $0.url?.scheme != "synapse" }
                for e in events { if !store.data.personal.contains(where: { $0.calendarEventID == e.eventIdentifier }) { store.data.personal.append(PersonalBlock(title: e.title ?? "Занято", start: e.startDate, end: e.endDate, calendarEventID: e.eventIdentifier)) } }; store.save(); store.notice = "События учтены в личном времени"
            } }
        }.motionStage(.editor, index: 1).navigationTitle("Календарь")
    }
}
