import WidgetKit
import SwiftUI
import ActivityKit
import Foundation

struct LiveLessonWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveLesson.self) { context in
            HStack { VStack(alignment: .leading) { Text("SYNAPSE").font(.caption.bold()); Text(context.state.subject).font(.headline); Text("Каб. " + context.state.room).font(.caption) }; Spacer(); Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).font(.title.bold()).monospacedDigit() }.padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.state.subject).font(.headline) }
                DynamicIslandExpandedRegion(.trailing) { Text("Каб. " + context.state.room) }
                DynamicIslandExpandedRegion(.bottom) { HStack { Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).monospacedDigit(); Text("Далее: " + context.state.nextSubject).font(.caption) } }
            } compactLeading: { Image(systemName: "waveform") } compactTrailing: { Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).monospacedDigit().frame(width: 50) } minimal: { Image(systemName: "waveform") }.widgetURL(URL(string: "synapse://schedule"))
        }
    }
}
struct LiveFocusWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveFocus.self) { context in
            HStack {
                Label(context.state.rest ? "Перерыв" : "Фокус", systemImage: "timer")
                Spacer()
                FocusDigits(state: context.state).font(.title.bold())
            }.padding().activityBackgroundTint(.black).foregroundStyle(Color(red: 0.84, green: 0.71, blue: 1.0))
                .widgetURL(URL(string: "synapse://focus"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.state.rest ? "Перерыв" : "Фокус") }
                DynamicIslandExpandedRegion(.trailing) { FocusDigits(state: context.state) }
            } compactLeading: { Image(systemName: "timer") } compactTrailing: { FocusDigits(state: context.state).frame(width: 56) } minimal: { Image(systemName: "timer") }
            .widgetURL(URL(string: "synapse://focus"))
        }
    }
}
struct FocusDigits: View {
    let state: LiveFocus.ContentState
    var body: some View {
        if let end = state.deadline {
            Text(timerInterval: min(end, Date())...end, countsDown: true).monospacedDigit()
        } else { Text("Пауза").font(.caption) }
    }
}
