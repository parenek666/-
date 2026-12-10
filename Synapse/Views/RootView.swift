import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Group {
            if store.data.preferences.onboarded {
                TabView {
                    NavigationStack { TodayView() }.tabItem { Label("Сегодня", systemImage: "circle.hexagongrid.fill") }
                    NavigationStack { HomeworkView() }.tabItem { Label("ДЗ", systemImage: "checkmark.circle") }
                    NavigationStack { ScheduleView() }.tabItem { Label("Расписание", systemImage: "calendar") }
                    NavigationStack { SourcesView() }.tabItem { Label("Исходники", systemImage: "tray.full") }
                    NavigationStack { ProfileView() }.tabItem { Label("Профиль", systemImage: "person.crop.circle") }
                }.tint(Color(hex: store.data.preferences.secondaryHex))
            } else { OnboardingView() }
        }
        .sheet(isPresented: $store.showCapture) { NavigationStack { CaptureView() } }
        .sheet(isPresented: $store.showChat) { NavigationStack { ChatView() } }
        .sheet(isPresented: $store.showPlan) { NavigationStack { PlanView() } }
        .alert("SYNAPSE", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) { Button("Понятно") { store.notice = nil } } message: { Text(store.notice ?? "") }
    }
}
struct TodayView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        Screen {
            Text("S Y N A P S E").font(.synapse(12)).tracking(3).foregroundStyle(.secondary)
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "ru_RU")))).font(.synapse(12)).textCase(.uppercase).foregroundStyle(.secondary)
            GlowTitle(text: store.data.preferences.theme.minimal ? "Всё спокойно." : "На шаг\nвпереди.")
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let current = SchoolClock.current(store.effectiveLessons, at: context.date)
                let next = SchoolClock.next(store.effectiveLessons, at: context.date)
                VStack(alignment: .leading, spacing: 12) {
                    if let current {
                        Label(current.subject.uppercased() + (current.room.isEmpty ? "" : " · КАБ. " + current.room), systemImage: "circle.fill").font(.synapse(11)).padding(9).background(.ultraThinMaterial, in: Capsule())
                        Text(timer(end: current.end, now: context.date)).font(.synapse(70, .bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).modifier(DeepGlow(color: Color(hex: store.data.preferences.primaryHex), intensity: store.data.preferences.textGlow))
                        HStack { Text("до звонка"); Spacer(); Text(current.teacher) }.font(.synapse(12, .medium)).foregroundStyle(.secondary)
                        ProgressView(value: min(1, max(0, context.date.timeIntervalSince(current.start) / max(1, current.end.timeIntervalSince(current.start))))).tint(Color(hex: store.data.preferences.secondaryHex))
                    } else if let next {
                        Text("До следующего урока").font(.synapse(13)).foregroundStyle(.secondary)
                        Text(next.start, style: .relative).font(.synapse(44, .bold)).modifier(DeepGlow(color: Color(hex: store.data.preferences.primaryHex), intensity: store.data.preferences.textGlow))
                    } else { EmptyCard(title: "Время для себя", detail: "Добавь расписание вручную, из фото или подключи СГО 73.", symbol: "sparkles") }
                    if let next { GlassCard { Text("ДАЛЕЕ").font(.synapse(10)).foregroundStyle(.secondary); HStack { Text(next.start, style: .time); Text(next.subject); Spacer(); Text(next.room) }.font(.synapse(17, .bold)) } }
                }
            }
            let ready = store.pending.filter { $0.state == .ready }.count
            Button { store.showPlan = true } label: {
                GlassCard { Text("SYNAPSE УЖЕ ПОЗАБОТИЛСЯ").font(.synapse(10)).foregroundStyle(.secondary); Text("\(ready) решений готово").font(.synapse(23, .bold)); Text("\(store.pending.count) заданий · ~\(store.pending.reduce(0) { $0 + $1.estimateMinutes }) минут").font(.synapse(12)).foregroundStyle(.secondary) }
            }.buttonStyle(.plain)
            if let h = store.pending.first(where: { $0.state == .clarification }) { Text(h.subject + ": " + h.error).font(.synapse(13)).foregroundStyle(.secondary) }
            CaptureActions()
            HStack { Button("План дня", systemImage: "calendar.badge.clock") { store.showPlan = true }; Spacer(); Button("Спросить ИИ", systemImage: "waveform") { store.showChat = true } }.font(.synapse(13)).padding(.top, 4)
            if let sync = store.data.school.lastSync { Text("СГО обновлён \(sync.formatted(date: .abbreviated, time: .shortened))").font(.synapse(10)).foregroundStyle(.secondary) }
        }.toolbar(.hidden, for: .navigationBar).refreshable { await store.syncSchool() }
    }
    private func timer(end: Date, now: Date) -> String { let seconds = max(0, Int(end.timeIntervalSince(now))); return String(format: "%02d:%02d", seconds / 60, seconds % 60) }
}
struct CaptureActions: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        switch store.data.preferences.layout {
        case .capsule: PrimaryButton(title: "Фото задания", symbol: "plus") { store.showCapture = true }
        case .split: HStack { PrimaryButton(title: "Фото", symbol: "camera") { store.showCapture = true }; Button("Файл", systemImage: "doc.badge.plus") { store.showCapture = true }.buttonStyle(.bordered).controlSize(.large) }
        case .composer: Button { store.showCapture = true } label: { GlassCard { HStack { Text("Кинь сюда фото или файл").font(.synapse(13)).foregroundStyle(.secondary); Spacer(); Image(systemName: "plus.circle.fill").font(.title) } } }.buttonStyle(.plain)
        }
    }
}
