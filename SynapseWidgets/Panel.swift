import Foundation
import SwiftUI
import WidgetKit

struct Panel: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.dynamicTypeSize) private var type
    let kind: Kind
    let e: Entry
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }
    private var accessory: Bool { family == .accessoryInline || family == .accessoryRectangular || family == .accessoryCircular }
    private var full: Bool { !accessory && showsBackground && rendering == .fullColor }
    private var ink: Color { full ? .white : .primary }
    private var accent: Color { full ? kind.color : .primary }
    private var symbol: String {
        switch kind {
        case .camera: return "camera.fill"
        case .add: return "plus"
        case .focus: return "timer"
        case .next: return "location.fill"
        case .load, .tasks: return "checklist"
        default: return "bell.fill"
        }
    }
    private var shortcut: Bool { kind == .camera || kind == .add }
    var body: some View {
        Group {
            if accessory { lock }
            else {
                Group {
                    switch kind {
                    case .dashboard: board
                    case .agenda: agenda
                    case .tasks: work
                    case .add, .camera: quick
                    default: mini
                    }
                }
                .foregroundStyle(ink)
                .fontDesign(.rounded)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .widgetURL(kind.url)
        .containerBackground(for: .widget) {
            if !accessory {
                ZStack {
                    Color(red: 0.029, green: 0.045, blue: 0.073)
                    RadialGradient(colors: [kind.color.opacity(0.35), kind.color.opacity(0.095), .clear],
                                   center: UnitPoint(x: 0.97, y: 0.02), startRadius: 0, endRadius: large ? 275 : 170)
                    if kind != .agenda && kind != .tasks {
                        GeometryReader { g in
                            let width = g.size.width
                            ForEach(0..<9, id: \.self) { i in
                                Ellipse().stroke(kind.color.opacity(0.13), lineWidth: 0.7)
                                    .frame(width: width * 0.84, height: width * 0.31)
                                    .rotationEffect(.degrees(-31 + Double(i) * 3.8))
                                    .position(x: width * 0.94, y: 12)
                            }
                        }
                    }
                }
            }
        }
    }

    private func tag(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon).font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.75).widgetAccentable()
    }
    private func headline(_ text: String, size: CGFloat = 25) -> some View {
        Text(text).font(.system(size: size, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.55)
    }
    private func badge(_ key: Kind, _ icon: String) -> some View {
        Link(destination: key.url) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                .frame(width: 33, height: 33).background(accent.opacity(0.15), in: Circle()).foregroundStyle(accent)
        }.accessibilityLabel(Text(key.title))
    }
    @ViewBuilder private var clock: some View {
        if let end = e.until, end > e.date {
            if e.immediate {
                Text(timerInterval: e.date...end, countsDown: true, showsHours: false)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.62)
            } else {
                Text(e.time(end)).monospacedDigit()
            }
        } else { Text("—") }
    }
    private var state: String {
        if e.current != nil { return "До звонка" }
        if e.next == nil { return e.snapshot == nil ? "Откройте SYNAPSE" : "Нет занятий" }
        if e.heading != "Сегодня" { return e.heading }
        return e.immediate ? "До урока" : "Начало"
    }
    private var board: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                tag(e.heading, "calendar")
                Spacer()
                badge(.camera, "camera")
                badge(.add, "plus")
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    headline(e.active?.subject ?? (e.snapshot == nil ? "SYNAPSE" : "Свободно"), size: 26)
                    Text(roomLine).font(.system(size: 12, weight: .medium)).foregroundStyle(ink.opacity(0.72)).lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    clock.font(.system(size: 25, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .multilineTextAlignment(.trailing).frame(width: 86)
                    Text(state).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.72)
                }
            }
            segments
            if !e.day.isEmpty {
                GeometryReader { g in
                    let count = max(1, min(5, Int(g.size.height / 21)))
                    let rest = e.day.filter { $0.start > (e.active?.start ?? e.date) }
                    VStack(spacing: 0) {
                        if rest.isEmpty {
                            Text("Последний урок").font(.caption).foregroundStyle(ink.opacity(0.7))
                        } else {
                            ForEach(rest.prefix(count)) { item in
                                lesson(item).frame(height: 21)
                            }
                        }
                    }
                }
            } else {
                Spacer()
                Text(e.snapshot == nil ? "Откройте приложение, чтобы обновить данные" : "Ближайших уроков нет")
                    .font(.caption).lineLimit(2)
                Spacer()
            }
            Divider().overlay(ink.opacity(0.12))
            HStack {
                Link(destination: Kind.tasks.url) {
                    HStack { tag("Домашние задания", "checklist"); Spacer()
                        Text("\(e.count) · \(e.durationText)").font(.system(size: 13, weight: .semibold)) }
                }
            }
            firstTask
        }
    }
    private var roomLine: String {
        guard let lesson = e.active else { return "Расписание" }
        let room = lesson.room.isEmpty ? "" : "Каб. \(lesson.room)  ·  "
        return room + e.time(lesson.start) + "–" + e.time(lesson.end)
    }
    private var segments: some View {
        HStack(spacing: 4) {
            ForEach(e.day.prefix(12)) { item in
                Capsule().fill(item.id == e.active?.id ? accent : ink.opacity(item.end <= e.date ? 0.44 : 0.14))
            }
        }.frame(height: 4).accessibilityHidden(true)
    }
    private func lesson(_ item: Lesson) -> some View {
        HStack(spacing: 10) {
            Text(e.time(item.start)).monospacedDigit().frame(width: 46, alignment: .leading)
                .foregroundStyle(ink.opacity(0.66))
            Text(item.subject).fontWeight(.semibold)
            Spacer(minLength: 2)
            Text(item.room).fontWeight(.medium).foregroundStyle(accent)
        }.font(.system(size: 14, design: .rounded)).lineLimit(1).minimumScaleFactor(0.75)
    }
    private var agenda: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                tag(e.heading, "calendar")
                Spacer()
                if !e.day.isEmpty { Text("\(e.day.count) ур.").font(.caption.bold()) }
            }
            segments
            if e.day.isEmpty {
                Spacer()
                Text(e.snapshot == nil ? "Откройте SYNAPSE" : "Нет занятий").font(.headline)
            } else {
                let items = large ? e.day : e.day.filter { $0.end > e.date }
                ForEach(items.prefix(large ? 10 : 4)) { item in
                    lesson(item).foregroundStyle(item.id == e.active?.id ? accent : ink)
                        .opacity(item.end <= e.date ? 0.48 : 1)
                }
            }
            Spacer(minLength: 0)
        }
    }
    private var firstTask: some View {
        HStack {
            Text(e.snapshot?.homeworkTitle ?? (e.count > 0 ? "Открыть задания" : "Нет активных заданий"))
                .font(.system(size: 14, weight: .medium)).lineLimit(1).privacySensitive()
            Spacer(minLength: 3)
            if let id = e.snapshot?.homeworkID {
                Button(intent: FinishHomeworkIntent(id: id)) {
                    Image(systemName: "checkmark.circle").font(.title2).foregroundStyle(accent)
                }.buttonStyle(.plain).accessibilityLabel("Выполнено")
            }
        }.frame(minHeight: 25)
    }
    private var work: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack { tag("Задания", "checklist"); Spacer(); if !small { badge(.add, "plus") } }
            headline("\(e.count) · \(e.durationText)", size: small ? 20 : 26)
            if small {
                Text(e.tasks.first?.subject ?? (e.snapshot == nil ? "Откройте приложение" : "Готово"))
                    .font(.callout.bold()).lineLimit(1)
                Text(e.tasks.first?.title ?? "").font(.caption).lineLimit(2).privacySensitive()
            } else { firstTask }
            if large {
                Divider().overlay(ink.opacity(0.2))
                ForEach(e.tasks.dropFirst().prefix(4)) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.subject).font(.system(size: 15, weight: .bold))
                            Text(item.title).font(.system(size: 13)).opacity(0.7).privacySensitive()
                        }.lineLimit(1)
                        Spacer()
                        Text(item.minutes > 0 ? "\(item.minutes) мин" : "—").font(.caption).foregroundStyle(accent)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
    private var quick: some View {
        HStack {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 27, weight: .semibold))
                    .frame(width: 49, height: 49).foregroundStyle(full ? Color.black : Color.primary)
                    .background(full ? accent : accent.opacity(0.16), in: Circle()).widgetAccentable()
                Spacer(minLength: 0)
                headline(kind.title, size: small ? 19 : 23)
                if let subject = e.current?.subject {
                    Text(subject).font(.caption).lineLimit(1).privacySensitive()
                }
            }
            if !small { Spacer(); badge(.camera, "camera.fill") }
        }
    }
    private var mini: some View {
        VStack(alignment: .leading, spacing: 4) {
            tag(kind == .school ? state : kind.title, symbol)
            Spacer(minLength: 1)
            switch kind {
            case .load:
                headline("\(e.durationText)", size: 36)
                Text("Заданий · \(e.count)").font(.caption.bold())
                if let ready = e.snapshot?.ready { Text("Решений · \(ready)").font(.caption).opacity(0.7) }
            case .next:
                headline(e.next?.room.isEmpty == false ? e.next!.room : "—", size: 47)
                headline(e.next?.subject ?? "Нет уроков", size: 18)
                if let lesson = e.next { Text(e.time(lesson.start)).font(.caption) }
            case .focus:
                focusTime.font(.system(size: 32, weight: .bold, design: .rounded))
                Text(e.snapshot?.focus?.goal ?? "Начать сеанс").font(.subheadline).lineLimit(2).privacySensitive()
            default:
                clock.font(.system(size: 34, weight: .bold, design: .rounded))
                headline(e.active?.subject ?? "SYNAPSE", size: 18)
                if let item = e.active, !item.room.isEmpty { Text("Каб. " + item.room).font(.caption) }
            }
            if !small { Spacer(minLength: 1); segments }
        }
    }
    @ViewBuilder private var focusTime: some View {
        if let session = e.snapshot?.focus {
            if let end = session.deadline, end > e.date {
                Text(timerInterval: e.date...end, countsDown: true).monospacedDigit()
            } else {
                let left = session.left(at: e.date)
                Text(String(format: "%02d:%02d", left / 60, left % 60)).monospacedDigit()
            }
        } else { Text("Фокус") }
    }
    @ViewBuilder private var lockValue: some View {
        switch kind {
        case .load: Text("\(e.count)")
        case .focus: focusTime
        case .next: Text(e.next?.room ?? "—")
        default: clock
        }
    }
    private var lockTitle: String {
        switch kind {
        case .school: return e.active?.subject ?? state
        case .next: return e.next?.subject ?? kind.title
        case .load: return "Задания · \(e.durationText)"
        default: return kind.title
        }
    }
    @ViewBuilder private var lock: some View {
        if family == .accessoryInline {
            Label(lockTitle, systemImage: symbol)
        } else if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                if shortcut {
                    Image(systemName: kind == .add ? "square.and.pencil" : symbol).font(.title2).widgetAccentable()
                } else {
                    VStack(spacing: 1) {
                        Image(systemName: symbol).font(.caption2).widgetAccentable()
                        lockValue.font(.system(size: 16, weight: .bold)).minimumScaleFactor(0.55)
                    }.padding(4).lineLimit(1).multilineTextAlignment(.center)
                }
            }.accessibilityLabel(Text(lockTitle))
        } else if shortcut {
            HStack(spacing: 9) {
                ZStack { AccessoryWidgetBackground(); Image(systemName: symbol).font(.title3.bold()) }
                    .frame(width: 36, height: 36)
                Text(kind.title).font(.headline).minimumScaleFactor(0.76).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading) {
                Label(lockTitle, systemImage: symbol).font(.caption.bold()).lineLimit(1).widgetAccentable()
                lockValue.font(.headline).lineLimit(1)
            }.privacySensitive()
        }
    }
}

