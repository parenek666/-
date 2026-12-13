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

struct LiveFocus: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var deadline: Date?
        var remaining: Int
        var rest: Bool
    }
    var title: String
}
