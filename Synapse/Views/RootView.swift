import SwiftUI

enum Destination: Int, CaseIterable, Identifiable {
    case today, work, inbox, settings, schedule
    var id: Int { rawValue }
    var name: String { ["Сегодня", "Задания", "Входящие", "Профиль", "Уроки"][id] }
    var glyph: String { ["sun.max", "checklist", "tray", "slider.horizontal.3", "calendar"][id] }
}
struct RootView: View {
    @Environment(\.scenePhase) private var audioPhase
    @State private var pull: CGFloat = 0
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        let p = store.data.preferences
        Group {
            if p.onboarded || !store.enteredScene {
                ZStack {
                    SceneHome()
                        .allowsHitTesting(store.tab == -1)
                    if store.tab >= 0 {
                        NavigationStack {
                            Group {
                                switch store.tab {
                                case 1: HomeworkView()
                                case 2: SourcesView()
                                case 3: ProfileView()
                                case 4: ScheduleView()
                                default: TodayView()
                                }
                            }
                            .toolbar(.hidden, for: .navigationBar)
                        }
                        .id(store.tab)
                        .safeAreaInset(edge: .top, spacing: 0) {
                            HStack {
                                Button {
                                    store.tab = -1
                                } label: {
                                    Label("На главную", systemImage: "chevron.left")
                                        .font(.subheadline.bold()).padding(.horizontal, 16).frame(minHeight: 44)
                                        .background(.thinMaterial, in: Capsule())
                                }.buttonStyle(InkPress())
                                Spacer()
                            }.overlay {
                                Capsule().fill(Color.secondary.opacity(0.42)).frame(width: 38, height: 4)
                                    .accessibilityHidden(true).allowsHitTesting(false)
                            }
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                                    .onChanged { gesture in
                                        guard MotionEngine.allowed(p, reduced) else { return }
                                        let dy = max(0, gesture.translation.height)
                                        pull = 225 * dy / (dy + 260)
                                    }
                                    .onEnded { gesture in
                                        let close = gesture.translation.height > 92 ||
                                            (gesture.translation.height > 22 && gesture.predictedEndTranslation.height > 174)
                                        withAnimation(p.transition(reduced)) {
                                            pull = 0
                                            if close { store.tab = -1 }
                                        }
                                    }
                            )
                            .padding(.horizontal, p.gutter).padding(.vertical, 4).background(p.paper)
                        }
                        .scaleEffect(x: 1 - pull / 1200, y: 1 - pull / 3500, anchor: .top)
                        .clipShape(RoundedRectangle(cornerRadius: min(36, pull / 3), style: .continuous))
                        .offset(y: pull)
                        .onDisappear { pull = 0 }
                        .transition(MotionEngine.allowed(p, reduced)
                            ? MotionEngine.route(store.tab)
                            : .identity)
                    }
                }
            } else { OnboardingView() }
        }
        .animation(MotionEngine.allowed(p, reduced) ? MotionEngine.response : nil, value: store.tab)
        #if DEBUG
        .overlay(alignment: .bottom) { MotionDiagnostics() }
        #endif
        .onChange(of: store.tab) { old, new in
            if new < 0 { AudioManager.shared.play("close") }
            else if old >= 0 { AudioManager.shared.play("tab") }
        }
        .onChange(of: store.showChat) { _, open in AudioManager.shared.play(open ? "reveal" : "back") }
        .onChange(of: store.showCapture) { _, open in AudioManager.shared.play(open ? "add" : "back") }
        .onChange(of: store.showPlan) { _, open in AudioManager.shared.play(open ? "page" : "back") }
        .modifier(SoundEvents(store: store))
        .toggleStyle(AudibleSwitch())
        .onChange(of: audioPhase, initial: true) { _, phase in
            if phase == .active { AudioManager.shared.launch() }
            else { AudioManager.shared.stop() }
        }
        .tint(p.accent)
        .environment(\.timeZone, TimeZone(identifier: p.timeZoneID) ?? .current)
        .environment(\.locale, Locale(identifier: "ru_RU"))
        .sheet(isPresented: $store.showCapture) { NavigationStack { CaptureView() } }
        .sheet(isPresented: $store.showChat) { NavigationStack { ChatView() } }
        .sheet(isPresented: $store.showPlan) { NavigationStack { PlanView() } }
        .sheet(isPresented: $store.showCommands, onDismiss: runCommand) { CommandView() }
        .fullScreenCover(isPresented: $store.showFocus) { FocusView() }
        .alert("SYNAPSE", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) { Button("Понятно") { store.notice = nil } } message: { Text(store.notice ?? "") }
    }
    private func runCommand() {
        defer { store.afterCommand = nil }
        switch store.afterCommand {
        case 5: store.showCapture = true
        case 6: store.showPlan = true
        case 7: store.startFocus(store.pending.first, minutes: 5)
        case 8: store.showChat = true
        case 9: store.startFocus(store.pending.first, minutes: 10)
        default: break
        }
    }
}
struct Masthead: View {
    @AppStorage("synapse.motion.icons") private var iconMode = 1
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject var store: AppStore
    var name: String
    var body: some View {
        HStack(spacing: 11) {
            Button { store.tab = -1 } label: {
                let p = store.data.preferences
                if p.theme == .prism, let icon = [0:0,1:2,2:3,3:4,4:1][store.tab] {
                    if iconMode == 1 {
                        let glyphs = ["alarm.fill","calendar","checklist","envelope.fill","gearshape.fill","play.fill"]
                        Image(systemName: glyphs[icon]).font(.system(size: 32, weight: .semibold))
                            .symbolRenderingMode(.palette).foregroundStyle(p.accent,Color.white)
                            .symbolEffect(.pulse, options: .repeating, isActive: MotionEngine.allowed(p, reduced))
                            .frame(width: 55, height: 55)
                    } else {
                    Image("Crystal\(icon)").resizable().scaledToFit()
                        .frame(width: 55, height: 55).lightPass()
                        .background(Circle().fill(p.accent.opacity(0.11)))
                        .overlay(Circle().strokeBorder(p.accent.opacity(0.28), lineWidth: 0.75))
                        .hueRotation(.degrees(p.sceneHue)).shadow(color: p.accent.opacity(0.26), radius: 8)
                    }
                } else {
                    SynapseMark().stroke(p.accent, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .frame(width: 26, height: 21).frame(width: 44, height: 44).contentShape(Rectangle())
                }
            }.buttonStyle(InkPress()).accessibilityLabel("На главную")
            MotionText(text: name)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .tracking(-0.65).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if store.data.focus != nil {
                Button("К таймеру", systemImage: "timer") { store.showFocus = true }.labelStyle(.iconOnly).frame(minWidth: 44)
            }
            Button { store.showCommands = true } label: {
                Image(systemName: "magnifyingglass").font(.title3).frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle()).contentShape(Circle())
            }.buttonStyle(InkPress()).accessibilityLabel("Команды и поиск").foregroundStyle(.primary)
        }.padding(.horizontal, -7).motionRow(.commands, 1)
    }
}
struct Counter: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    var seconds: Int
    var value: String {
        if seconds >= 3600 { return String(format: "%d:%02d:%02d", seconds/3600, seconds/60%60, seconds%60) }
        return String(format: "%02d:%02d", seconds/60, seconds%60)
    }
    var body: some View {
        let p = store.data.preferences
        Text(value).font(p.dialDigits == true ? .system(size: 104, weight: .regular, design: .monospaced) : .custom("Jost-Bold", size: 104, relativeTo: .largeTitle))
            .monospacedDigit().tracking(-4).lineLimit(1).minimumScaleFactor(0.36)
            .foregroundStyle(p.accent)
            .prismFace(p).contentTransition(.numericText(countsDown: true))
            .animation(MotionEngine.allowed(p, reduced) ? MotionEngine.number : nil, value: seconds)
            .modifier(DeepGlow(color: p.accent, intensity: p.quiet ? 0 : p.textGlow))
            .accessibilityLabel("\(seconds / 60) мин \(seconds % 60) сек")
    }
}
struct MinuteScale: View {
    var fraction: Double
    var body: some View {
        Canvas { context, size in
            for i in 0...48 {
                let x = 1 + CGFloat(i) / 48 * (size.width - 2)
                let nearest = abs(CGFloat(i) - CGFloat(fraction) * 48)
                let height: CGFloat = (i % 6 == 0 ? 17 : 8) + max(0, 1 - nearest / 2.2) * 10
                let rect = CGRect(x: x, y: (size.height-height)/2, width: 2, height: height)
                let passed = Double(i) / 48 <= fraction
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(passed ? .accentColor : .secondary.opacity(0.38)))
            }
        }.frame(height: 28).lightPass().accessibilityHidden(true)
    }
}
struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @State private var add = false
    var body: some View {
        let p = store.data.preferences
        let lessons = store.effectiveLessons
        let tasks = store.pending
        let cal = SchoolClock.calendar(p.timeZoneID)
        TimelineView(.everyMinute) { clock in
            let now = clock.date
            let day = lessons.filter { cal.isDate($0.start, inSameDayAs: now) }
            let current = SchoolClock.current(day, at: now)
            let next = SchoolClock.next(day, at: now)
            let hour = cal.component(.hour, from: now)
            let priority = tasks.first
            Screen(.today) {
                Masthead(name: "Synapse")
                HStack {
                    Text(now, format: .dateTime.weekday(.wide).day().month(.wide)).textCase(.uppercase).motionUpdate(cal.startOfDay(for: now))
                    Spacer()
                    if let first = day.first, first.start <= now, now < (day.last?.end ?? now) {
                        Text(current == nil ? "ПЕРЕМЕНА" : "УРОК \(day.filter { $0.start <= now }.count) / \(day.count)").foregroundStyle(p.accent)
                    }
                }.font(.system(.caption, design: .monospaced, weight: .medium))
                if let change = store.data.lessonChanges?.first, (change.before + change.after).contains(where: { cal.isDate($0.start, inSameDayAs: now) }), cal.isDate(change.time, inSameDayAs: now) {
                    Button("Изменения в расписании", systemImage: "calendar.badge.exclamationmark") { store.tab = 4 }.font(.subheadline)
                }
                if let lesson = current ?? next {
                    LessonHero(lesson: lesson, active: current != nil).motionUpdate(lesson.id)
                    ForEach(day.filter { $0.start > lesson.start }.prefix(2)) { l in
                        Button { store.tab = 4 } label: {
                            HStack {
                                Text(l.start, style: .time).monospacedDigit().foregroundStyle(.secondary)
                                Text(l.subject).font(.synapse(17, .bold))
                                Spacer()
                                Text(l.room).foregroundStyle(.secondary)
                            }.frame(minHeight: 40).contentShape(Rectangle())
                        }.buttonStyle(InkPress()).motionRow(.today, day.firstIndex(where: { $0.id == l.id }) ?? 1)
                    }
                } else {
                    let later = SchoolClock.next(lessons, at: now)
                    let block = store.data.personal.filter { $0.end > now && cal.isDate($0.start, inSameDayAs: now) }.min { $0.start < $1.start }
                    Kicker(hour >= 19 ? "Вечер · до завтра" : hour < 12 ? "Утро" : "Осталось на день")
                    VStack(alignment: .leading, spacing: 6) {
                        if let task = priority, p.homeWorkFirst != false || block == nil {
                            GlowTitle(text: task.subject, size: 38)
                            Text(task.text).lineLimit(3).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                            Text("около \(task.estimateMinutes) мин").motionUpdate(task.estimateMinutes, numeric: true).font(.title.bold()).foregroundStyle(p.accent)
                        } else if let block {
                            GlowTitle(text: block.title); Text(block.start, style: .time).font(.largeTitle.bold()).foregroundStyle(p.accent)
                        } else if let later {
                            GlowTitle(text: later.subject); Text(later.start, style: .date); Text(later.start, style: .time).font(.title.bold()).foregroundStyle(p.accent)
                        } else {
                            GlowTitle(text: "Ваш день", size: 43)
                            Text("Расписания пока нет. Добавьте первый урок или выберите снимок.").frame(maxWidth: 235, alignment: .leading)
                            Button("Добавить урок", systemImage: "calendar.badge.plus") { add = true }.frame(minHeight: 44)
                        }
                    }.frame(minHeight: 160, alignment: .leading)
                    .background { Fold(p: p).offset(x: 93, y: -28).opacity(0.64).clipped() }
                    if let block, priority != nil, p.homeWorkFirst != false {
                        Button { store.showPlan = true } label: { HStack { Text(block.start, style: .time); Text(block.title); Spacer(); Image(systemName: "arrow.up.right") } }
                    }
                    if let later, priority != nil || block != nil {
                        Button { store.tab = 4 } label: { HStack { Text(later.start, style: .date); Text(later.subject); Spacer(); Text(later.start, style: .time) } }.font(.callout)
                    }
                }
                if let priority {
                    SectionBlock {
                        Button { store.tab = 1 } label: {
                            HStack { Kicker("Задания · \(tasks.count)"); Spacer(); Text("≈ \(tasks.reduce(0) { $0 + $1.estimateMinutes }) мин"); Image(systemName: "arrow.up.right") }
                        }
                        if current != nil || next != nil || p.homeWorkFirst == false {
                            NavigationLink { HomeworkDetail(id: priority.id) } label: {
                                Text(priority.subject + " · " + priority.text).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(InkPress())
                        }
                        PrimaryButton(title: store.data.focus == nil ? "Начать с 5 минут" : "Вернуться к таймеру", symbol: "play.fill") { store.startFocus(priority, minutes: 5) }
                    }
                } else { CaptureActions() }
                HStack {
                    Button("План", systemImage: "calendar.badge.clock") { store.showPlan = true }
                    Spacer()
                    Button("Фото", systemImage: "camera") { store.showCapture = true }
                    Spacer()
                    Button("Спросить", systemImage: "text.bubble") { store.showChat = true }
                }.font(.subheadline).frame(minHeight: 44)
                if let sync = store.data.school.lastSync { Text("СГО · \(sync.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary) }
            }
        }.sheet(isPresented: $add) { NavigationStack { LessonEditor(day: Date()) } }
        .refreshable { if Vault.read("sgo-at") != nil { await store.syncSchool() } }
    }
}
struct LessonHero: View {
    @EnvironmentObject var store: AppStore
    let lesson: Lesson
    let active: Bool
    var body: some View {
        let p = store.data.preferences
        VStack(alignment: .leading, spacing: 7) {
            GlowTitle(text: lesson.subject, size: 38)
            Text([lesson.room.isEmpty ? "" : "Каб. " + lesson.room, lesson.teacher].filter { !$0.isEmpty }.joined(separator: "   /   "))
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer().frame(height: 16)
            Kicker(active ? "До звонка" : "До начала")
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let target = active ? lesson.end : lesson.start
                Counter(seconds: max(0, Int(ceil(target.timeIntervalSince(context.date)))))
            }
            if active {
                MinuteScale(fraction: max(0, min(1, Date().timeIntervalSince(lesson.start) / max(lesson.end.timeIntervalSince(lesson.start), 1))))
                HStack { Text(lesson.start, style: .time); Spacer(); Text(lesson.end, style: .time) }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }.background(alignment: .topTrailing) {
            if p.theme == .prism && p.form != .none && !p.quiet {
                CrystalArt(index: 0, p: p).frame(width: 132, height: 132)
                    .offset(x: 18, y: 36).opacity(0.42 * p.atmosphere)
            } else {
            Fold(p: p).frame(height: 175).offset(x: 93, y: 9).opacity(0.8)
                .mask(LinearGradient(colors: [.clear, .white, .white], startPoint: .leading, endPoint: .trailing))
            }
        }.padding(.bottom, 4)
    }
}
struct CaptureActions: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        switch store.data.preferences.layout {
        case .capsule: PrimaryButton(title: "Фото задания", symbol: "plus") { store.showCapture = true }
        case .split: HStack { PrimaryButton(title: "Фото", symbol: "camera") { store.showCapture = true }; Button("Файл", systemImage: "doc.badge.plus") { store.showCapture = true }.buttonStyle(.bordered).controlSize(.large) }
        case .composer: Button { store.showCapture = true } label: { SectionBlock { HStack { Text("Добавить фото или файл").font(.synapse(13)).foregroundStyle(.secondary); Spacer(); Image(systemName: "plus.circle.fill").font(.title) } } }.buttonStyle(InkPress())
        }
    }
}

private struct SoundEvents: ViewModifier {
    @ObservedObject var store: AppStore
    func body(content: Content) -> some View {
        content
            .onChange(of: store.data.preferences.haptics, initial: true) { _, strength in
                AudioManager.shared.haptics = strength ?? 1
            }
            .onChange(of: store.busy) { _, active in AudioManager.shared.activity("loading", active: active) }
            .onChange(of: store.aiBusy) { _, active in AudioManager.shared.activity("aiThink", active: active) }
            .onChange(of: store.notice) { _, value in
                if value != nil { AudioManager.shared.play("notice") }
            }
            .onChange(of: store.data.chat.count) { count, next in
                guard next > count, let message = store.data.chat.last else { return }
                if message.role != "user" { AudioManager.shared.play("aiReply") }
            }
            .onChange(of: store.showCommands) { _, open in AudioManager.shared.play(open ? "menu" : "back") }
            .onChange(of: store.showFocus) { _, open in if !open { AudioManager.shared.play("close") } }
    }
}
