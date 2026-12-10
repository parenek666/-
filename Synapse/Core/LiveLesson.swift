import ActivityKit
import Foundation

struct LiveLesson: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var subject: String
        var room: String
        var start: Date
        var end: Date
        var nextSubject: String
    }
    var title: String
}
