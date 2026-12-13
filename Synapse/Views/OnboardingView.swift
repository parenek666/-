import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var setup = false
    var body: some View {
        let p = store.data.preferences
        NavigationStack {
            Screen(.welcome) {
                HStack {
                    SynapseMark().stroke(p.accent, lineWidth: 4).frame(width: 29, height: 24)
                    MotionText(text: "SYNAPSE", style: .tracking).font(.caption.bold()).tracking(2.5)
                    Spacer()
                    Button("Пропустить") { finish() }.frame(minHeight: 44)
                }
                if !setup {
                    if p.theme == .prism && !p.quiet && p.form != .none {
                        CrystalArt(index: 5, p: p).frame(height: 188).frame(maxWidth: .infinity)
                    } else { Fold(p: p).frame(height: p.form == .none || p.quiet ? 15 : 188).padding(.horizontal, -p.gutter) }
                    GlowTitle(text: "Как вас зовут?", size: 40)
                    TextField("Имя", text: $store.data.preferences.name).font(.title3).padding(.vertical, 12)
                    Text("Можно оставить пустым.").font(.caption).foregroundStyle(.secondary)
                    PrimaryButton(title: "Дальше") { withAnimation(p.transition(reduced)) { setup = true } }
                } else {
                    GlowTitle(text: "Расписание")
                    NavigationLink { SGOSettingsView() } label: {
                        SectionBlock { Label("Сетевой город", systemImage: "building.2"); Text(store.data.school.message).font(.footnote).foregroundStyle(.secondary) }
                    }
                    Button("Фото или PDF", systemImage: "doc.viewfinder") { store.showCapture = true }
                    if !store.data.materials.isEmpty { Text("Загружено · \(store.data.materials.count). Проверьте текст во входящих.").font(.caption) }
                    NavigationLink("Помощник и лимиты", destination: AISettingsView())
                    NavigationLink("Время и уведомления", destination: AutomationSettingsView())
                    Text("Уроки можно добавить вручную или загрузить из «Сетевого города».").font(.footnote).foregroundStyle(.secondary)
                    TextField("Часовой пояс", text: $store.data.preferences.timeZoneID).textInputAutocapitalization(.never).autocorrectionDisabled()
                    PrimaryButton(title: "Открыть дневник") { finish() }.disabled(TimeZone(identifier: p.timeZoneID) == nil)
                    Button("Назад") { withAnimation(p.transition(reduced)) { setup = false } }
                }
            }.toolbar(.hidden, for: .navigationBar)
        }
    }
    func finish() {
        store.tab = -1
        store.updatePreferences {
            if TimeZone(identifier: $0.timeZoneID) == nil { $0.timeZoneID = TimeZone.current.identifier }
            $0.onboarded = true
        }
    }
}
struct ThemeRail: View {
    @Namespace private var palette
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 19) {
                ForEach(ThemePreset.allCases) { t in
                    Button { store.updatePreferences { $0.apply(t) } } label: {
                        VStack(spacing: 9) {
                            RoundedRectangle(cornerRadius: 4).fill(Color(hex: t.primary)).frame(width: 70, height: 26)
                                .overlay { if store.data.preferences.theme == t { ZStack {
                                        RoundedRectangle(cornerRadius: 7).stroke(.primary, lineWidth: 1.5)
                                            .padding(-4).matchedGeometryEffect(id: "swatch", in: palette)
                                        Image(systemName: "checkmark").foregroundStyle(t.light ? .white : .black)
                                            .transition(.opacity.combined(with: .scale(scale: 0.75)))
                                    } } }
                            Text(t.rawValue).font(.caption).foregroundStyle(.primary)
                        }
                    }.buttonStyle(InkPress())
                }
            }.padding(.vertical, 8).padding(.horizontal, 5)
            .animation(store.data.preferences.transition(reduced), value: store.data.preferences.theme)
        }
    }
}
