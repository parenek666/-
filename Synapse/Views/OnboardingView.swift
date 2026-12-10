import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0
    var title: String { ["Привет.\nЯ SYNAPSE.", "Твой ключ.\nТвой помощник.", "Что у нас\nпо урокам?", "Кидай сюда\nвсё нужное.", "Твой цвет.\nТвоя форма."][step] }
    var body: some View {
        NavigationStack {
            Screen {
                HStack { Text("S Y N A P S E").font(.synapse(12)).tracking(3); Spacer(); Text("\(step + 1) / 5").font(.synapse(12)).foregroundStyle(.secondary) }.padding(.top, 12)
                GlowTitle(text: title, size: 38).padding(.top, 24)
                switch step {
                case 0:
                    Text("Расписание, задания и материалы — в одном ритме с тобой.").font(.synapse(16, .medium)).foregroundStyle(.secondary)
                    Image("BrandIcon").resizable().scaledToFit().frame(width: 132, height: 132).clipShape(RoundedRectangle(cornerRadius: 30)).frame(maxWidth: .infinity).padding(.vertical, 30)
                    GlassCard { Text("Настроим один раз").font(.synapse(21, .bold)); Text("01 · Подключим ИИ\n\n02 · Добавим расписание и учебники\n\n03 · Выберем атмосферу").font(.synapse(15)).padding(.top, 12) }
                case 1:
                    Text("Вставь ключ своего провайдера и укажи модель. Ключ хранится в Keychain на iPhone.").font(.synapse(15)).foregroundStyle(.secondary)
                    NavigationLink { AISettingsView() } label: { GlassCard { Label("Подключить ИИ", systemImage: "key.horizontal").font(.synapse(21, .bold)); Text(Vault.read("ai-key") == nil ? "Провайдер → ключ → модель → проверка" : "Ключ сохранён · можно проверить подключение").font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(.plain)
                    Text("При запросе выбранное условие и подходящие фрагменты учебника отправляются указанному тобой провайдеру. Расход ограничивается дневным лимитом.").font(.synapse(13)).foregroundStyle(.secondary)
                case 2:
                    Text("Подключи СГО 73 через Госуслуги либо добавь расписание из фото. Результат распознавания нужно подтвердить.").font(.synapse(15)).foregroundStyle(.secondary)
                    NavigationLink { SGOSettingsView() } label: { GlassCard { Label("Войти в СГО 73", systemImage: "building.2").font(.synapse(21, .bold)); Text(store.data.school.message).font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(.plain)
                    Button { store.showCapture = true } label: { GlassCard { Label("Загрузить фото или PDF", systemImage: "doc.badge.plus"); Text("После загрузки: Исходники → материал → Распознать как расписание").font(.synapse(12)).foregroundStyle(.secondary) } }.buttonStyle(.plain)
                    NavigationLink("Добавить уроки вручную", destination: ScheduleView())
                case 3:
                    Text("Добавляй учебники, листы с заданиями и фото доски. Текст распознаётся на устройстве; предмет и срок можно уточнить.").font(.synapse(15)).foregroundStyle(.secondary)
                    PrimaryButton(title: "Добавить материалы", symbol: "plus") { store.showCapture = true }
                    ForEach(store.data.materials.suffix(4)) { m in GlassCard { Text(m.title).font(.synapse(17)); Text(m.kind.rawValue).font(.synapse(12)).foregroundStyle(.secondary) } }
                    Text("Материалов: \(store.data.materials.count)").font(.synapse(13)).foregroundStyle(.secondary)
                default:
                    NavigationLink { ThemeSettingsView() } label: { GlassCard { Text("Выбрать тему и свечение").font(.synapse(22, .bold)); Text("Spectrum · Aurora · Ion · Halo · NOIR · MIST\nЦвет, форма, deep glow, раскладка кнопок").font(.synapse(13)).foregroundStyle(.secondary) } }.buttonStyle(.plain)
                    TextField("Как тебя называть?", text: $store.data.preferences.name).textFieldStyle(.roundedBorder)
                    GlassCard { Label(store.data.school.lastSync == nil ? "СГО можно подключить позже" : "СГО подключён", systemImage: "checkmark.circle"); Label(Vault.read("ai-key") == nil ? "ИИ можно подключить позже" : "API-ключ сохранён", systemImage: "key"); Text("Ты всегда можешь вернуться к этим настройкам в профиле.").font(.synapse(13)).foregroundStyle(.secondary) }
                }
                HStack(spacing: 8) { ForEach(0..<5) { n in Capsule().fill(n <= step ? Color(hex: store.data.preferences.secondaryHex) : .primary.opacity(0.12)).frame(height: 3) } }.padding(.top, 28)
                PrimaryButton(title: step == 4 ? "Открыть SYNAPSE" : step == 0 ? "Начать настройку" : "Продолжить") {
                    if step == 4 { store.updatePreferences { $0.onboarded = true } }
                    else { withAnimation(.easeInOut(duration: 0.25)) { step += 1 } }
                }
                if step > 0 { HStack { Button("Назад") { step -= 1 }; Spacer(); if step < 4 { Button("Настроить позже") { step += 1 } } }.font(.synapse(12)).foregroundStyle(.secondary) }
            }.navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}
