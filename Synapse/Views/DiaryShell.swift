import SwiftUI

// The title has a measured slot in the root page. A pushed view uses its own navigation bar.
struct SectionStack: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var gate = DeviceGate.shared
    @AppStorage("synapse.autoStudent") private var autoStudent = true
    @State private var reconnect = false
    @State private var colors = false
    let tab: Int
    @Binding var pull: CGFloat

    var body: some View {
        let p = store.data.preferences
        NavigationStack {
            VStack(spacing: 0) {
                header(p)
                if store.data.school.requiresSignIn == true {
                    Button("Подтвердить вход в СГО", systemImage: "person.badge.key") { reconnect = true }
                        .font(.subheadline).padding(.vertical, 7)
                        .task(id: phase == .active && !gate.locked && !store.busy && autoStudent) {
                            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                            if SchoolEntry.shouldResume(expired: store.data.school.requiresSignIn == true,
                                optedIn: autoStudent, attempted: store.attemptedSchoolResume,
                                active: phase == .active, blocked: gate.locked || store.schoolLoginActive || store.busy || reconnect || colors || store.showFocus || store.showChat || store.showCapture || store.showPlan || store.showCommands) {
                                store.attemptedSchoolResume = true
                                reconnect = true
                            }
                        }
                }
                Group {
                    switch tab {
                    case 1: HomeworkView()
                    case 2: SourcesView()
                    case 3: ProfileView()
                    case 4: ScheduleView()
                    default: TodayView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .background(p.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $reconnect) { SchoolLogin(student: autoStudent) }
        }
    }

    private func header(_ p: Preferences) -> some View {
        HStack(spacing: 6) {
            if p.diary {
                Button { colors = true } label: {
                    Image(systemName: "paintpalette.fill").font(.title3).frame(width: 44,height: 44)
                }.accessibilityLabel("Цвет дневника")
                .sheet(isPresented: $colors) { DiaryPicker().presentationDetents([.medium, .large]) }
            } else {
                Button { store.tab = -1 } label: {
                    Image(systemName: "chevron.left").font(.body.bold())
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("На главную")
            }
            Text(tab == 4 ? "Расписание" : tab == 2 ? "Материалы" : Destination(rawValue: tab)?.name ?? "Сегодня")
                .font(.system(.title3, design: .default, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if p.diary {
                NavigationLink { GradeBoard() } label: {
                    Image(systemName: "chart.bar.fill").frame(width: 44,height: 44)
                }.accessibilityLabel("Оценки")
            }
            if p.diary || store.data.focus != nil {
                Button { store.showFocus = true } label: {
                    Image(systemName: "timer").frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("Фокус")
            }
            Button { store.showCommands = true } label: {
                Image(systemName: "magnifyingglass").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("Поиск и команды")
        }
        .buttonStyle(InkPress())
        .padding(.leading, 6).padding(.trailing, 10).padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(p.diary ? p.chrome : p.paper)
        .overlay(alignment: .bottom) { Divider() }
        .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { drag in
                guard !p.diary, MotionEngine.allowed(p, reduced) else { return }
                let y = max(0, drag.translation.height)
                pull = 265 * y / (y + 285)
            }
            .onEnded { drag in
                guard !p.diary else { return }
                let y = drag.translation.height
                withAnimation(p.transition(reduced)) {
                    pull = 0
                    if y > 92 || (y > 22 && drag.predictedEndTranslation.height > 174) { store.tab = -1 }
                }
            })
    }
}

struct DiaryShell: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var rail
    @State private var direction: CGFloat = 1
    static let tabs: [Destination] = [.today, .schedule, .work, .inbox, .settings]
    private static let titles = ["Сегодня", "Уроки", "ДЗ", "Входящие", "Профиль"]
    private static let symbols = ["sun.max", "calendar", "checkmark.square", "tray", "person.crop.circle"]
    static func index(_ tab: Int) -> Int { tabs.firstIndex { $0.id == tab } ?? 0 }

    var body: some View {
        let p = store.data.preferences
        let moving = MotionEngine.allowed(p, reduced)
        let index = Self.index(store.tab)
        VStack(spacing: 0) {
            ZStack {
                SectionStack(tab: Self.tabs[index].id, pull: .constant(0))
                    .id(index)
                    .transition(moving ? .leaf(direction) : .identity)
            }.clipped()
            HStack(spacing: 0) {
                ForEach(Self.tabs.indices, id: \.self) { i in
                    let selected = i == index
                    Button {
                        guard !selected else { return }
                        direction = i > index ? 1 : -1
                        store.tab = Self.tabs[i].id
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: Self.symbols[i])
                                .symbolVariant(selected ? .fill : .none)
                                .font(.system(size: 21, weight: .medium))
                                .frame(height: 24)
                                .scaleEffect(selected ? 1.07 : 1)
                            Text(Self.titles[i]).font(.caption2.weight(selected ? .semibold : .medium))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(selected ? p.accent : Color(hex: p.skin.light ? "58677D" : "A4B5CB"))
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .overlay(alignment: .top) {
                            if selected {
                                Capsule().fill(p.accent).frame(width: 34, height: 3)
                                    .matchedGeometryEffect(id: "bookmark", in: rail)
                            }
                        }
                    }.buttonStyle(InkPress())
                    .modifier(BookmarkFlight(i: i, p: p))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .background(p.chrome.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Divider() }
        }
        .background(p.paper.ignoresSafeArea())
        .overlay {
            if moving { InkWave(index: p.inkIndex, tint: p.accent).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true) }
        }
        .animation(moving ? .easeInOut(duration: 0.92) : nil, value: p.inkIndex)
        .animation(moving ? .spring(duration: 0.32, bounce: 0.07) : nil, value: index)
    }
}

extension AnyTransition {
    static func launch(point: UnitPoint, style: Int) -> AnyTransition {
        let rest = Portal(progress: 1, point: point, style: style)
        return .modifier(active: Portal(progress: 0, point: point, style: style), identity: rest)
    }
    static var notebook: AnyTransition {
        .modifier(active: PaperLift(progress: 0), identity: PaperLift(progress: 1))
    }
    static func leaf(_ sign: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: PageTurn(progress: 0, direction: sign),
                                         identity: PageTurn(progress: 1, direction: sign)),
                    removal: .opacity)
    }
}

// One continuously reversible transform on the real page. No placeholder or timer.
private struct Portal: AnimatableModifier {
    var progress: CGFloat
    let point: UnitPoint
    let style: Int
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        let t = min(1, max(0, progress))
        let k = 1 - t
        let pulse = TravelStrain.envelope(t) * 0.022
        let horizontal = abs(point.x - 0.5) > abs(point.y - 0.5)
        let width: CGFloat = Portal.widths.indices.contains(style) ? Portal.widths[style] : 0.78
        let height: CGFloat = Portal.heights.indices.contains(style) ? Portal.heights[style] : 0.78
        let turn = CGFloat(style % 3 - 1) * 4 * k
        content
            .scaleEffect(x: 1 - k * (1 - width) + (horizontal ? pulse : -pulse),
                         y: 1 - k * (1 - height) + (horizontal ? -pulse : pulse), anchor: point)
            .rotation3DEffect(.degrees(Double(turn)), axis: (x: horizontal ? 0 : 1, y: horizontal ? 1 : 0, z: 0), anchor: point, perspective: 0.16)
            .blur(radius: 2.4 * k * k)
            .opacity(Double(min(1, t * 1.65)))
    }
    static let widths: [CGFloat] = [0.56,0.82,0.64,0.48,0.7,0.83,0.72,0.62,0.95,0.74,0.84,0.92,0.54,0.90]
    static let heights: [CGFloat] = [0.56,0.95,0.64,0.72,0.94,0.63,0.89,0.79,0.74,0.91,0.82,0.69,0.96,0.68]
}

// The diary opens from its bottom binding, with a moving crease and a blue ruled edge.
private struct PaperLift: AnimatableModifier {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        let t = min(1, max(0, progress))
        let k = 1 - t
        content.overlay {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    Rectangle().fill(Color(hex: "1863CF")).frame(height: 2)
                    LinearGradient(colors: [.white.opacity(0.92), Color.blue.opacity(0.13), .clear],
                                   startPoint: .top, endPoint: .bottom).frame(height: 92)
                }
                .offset(y: geo.size.height * k - 94 * t)
                .opacity(Double(min(1, k * 4)))
            }.allowsHitTesting(false)
        }
        .blur(radius: 3 * k * k)
        .scaleEffect(x: 1 - 0.16 * k, y: 1 - 0.89 * k, anchor: .bottom)
        .rotation3DEffect(.degrees(-31 * Double(k)), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.28)
        .opacity(Double(min(1, t * 3)))
    }
}

private struct PageTurn: AnimatableModifier {
    var progress: CGFloat
    let direction: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        let k = 1 - min(1, max(0, progress))
        content
            .rotation3DEffect(.degrees(Double(10 * k * direction)), axis: (x: 0, y: 1, z: 0),
                              anchor: direction > 0 ? .leading : .trailing, perspective: 0.22)
            .offset(x: direction * k * 44)
            .blur(radius: 3.2 * sin(.pi * k))
            .opacity(Double(1 - k * k))
    }
}
