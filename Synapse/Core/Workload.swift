import Foundation

extension Homework {
    // All timings are local estimates. The provider only describes additional offline work.
    private var writingAndReview: Double {
        let copy = solution.filter { !$0.isWhitespace }
        let symbols = copy.filter { $0.isNumber || "=+−×÷√^/→≤≥".contains($0) }.count
        let reading = explanation.split(whereSeparator: \.isWhitespace).count
        let lines = solution.split(separator: "\n").count
        let writing = Double(copy.count - symbols) / 78 + Double(symbols) / 36
        let review = Double(reading) / 115 + Double(lines) * 0.21
        let level = difficulty == 3 ? 1.3 : difficulty == 1 ? 0.88 : 1
        return 1.0 + (writing + review) * level
    }

    mutating func estimate(using history: [Homework]) {
        guard manualMinutes != true else { estimateNote = nil; return }
        guard !solution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              state == .ready || state == .done else {
            estimateMinutes = 0
            estimateNote = nil
            return
        }
        let pace = history.filter {
            $0.id != id && $0.state == .done && $0.subject == subject &&
            !$0.solution.isEmpty && ($0.spentSeconds ?? 0) >= 60
        }.sorted { $0.updatedAt > $1.updatedAt }.prefix(7).map { task in
            Double(task.spentSeconds ?? 0) / 60 / (task.writingAndReview + Double(task.extraWorkMinutes ?? 0))
        }.sorted()
        let factor = pace.count < 2 ? 1.0 : min(1.75, max(0.7, pace[pace.count/2]))
        let extra = max(0, min(180, extraWorkMinutes ?? 0))
        let main = max(1, Int(ceil(writingAndReview * factor)))
        estimateMinutes = main + extra
        estimateNote = "Запись и проверка · \(main) мин" +
            (extra == 0 ? "" : "\nЧтение и практика · \(extra) мин") +
            (pace.count < 2 ? "" : "\nУчтён ваш темп по таймеру")
    }

    mutating func invalidateSolution() {
        solvedBy = nil; retryDate = nil; retryAttempts = nil
        state = .pending
        solution = ""; explanation = ""; error = ""
        extraWorkMinutes = nil; estimateNote = nil
        if manualMinutes != true { estimateMinutes = 0 }
    }
}

extension AppData {
    mutating func updateLegacyDurations() {
        let history = homework.filter { $0.state == .done && $0.spentSeconds != nil }
        for i in homework.indices where homework[i].manualMinutes == nil {
            // Keep legacy custom durations. The old automatic import always used 20.
            let manual = homework[i].estimateMinutes > 0 &&
                (homework[i].estimateMinutes != 20 || homework[i].origin != "СГО 73")
            homework[i].manualMinutes = manual
            homework[i].estimate(using: history)
        }
    }
}

extension Homework {
    static func missingSource(_ text: String) -> String? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "Нет условия. Введите текст задания или добавьте фото." }
        if s.range(of: #"^(?:см\.?\s*|задание\s+(?:на|во?)\s+)?(?:фото|вложени[еи]|файл[е]?|скриншот[е]?)[.!]?$"#, options: [.regularExpression,.caseInsensitive]) != nil {
            return "Вложение с условием недоступно. Добавьте файл или вставьте текст задания."
        }
        let ref = #"^(?:№|§|параграф|пар\.?|упр(?:ажнение)?\.?|зад(?:ание|ача)?\.?|номер|стр(?:аница)?\.?|с\.|прочитать|решить|выполнить|повторить|выучить|письменно|устно|и|\d|[\s,;.\-–—()])+[.]?$"#
        if s.contains(where: { $0.isNumber }), s.contains(where: { $0.isLetter || $0 == "№" || $0 == "§" }), s.range(of: ref, options: [.regularExpression,.caseInsensitive]) != nil {
            return "Есть только ссылка на учебник («\(s)»). Добавьте фото нужной страницы или полный текст задания."
        }
        return nil
    }
}
