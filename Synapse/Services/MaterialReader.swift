import Foundation
import Vision
import UIKit
import PDFKit
import ImageIO

enum MaterialReader {
    static func text(at url: URL) async throws -> String {
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            return try await Task.detached(priority: .userInitiated) {
                guard let pdf = PDFDocument(url: url) else { throw SynapseError.message("Не удалось прочитать PDF") }
                var sections: [String] = []
                // Text is indexed on device; the AI sees only selected excerpts.
                for i in 0..<min(pdf.pageCount, 1000) {
                    if let s = pdf.page(at: i)?.string, !s.isEmpty { sections.append("[Страница \(i+1)]\n\(s)") }
                }
                if sections.isEmpty { throw SynapseError.message("В PDF нет текстового слоя. Добавь фото нужной страницы для распознавания.") }
                return sections.joined(separator: "\n\n")
            }.value
        }
        if ["txt", "md", "csv", "json"].contains(ext) { return try String(contentsOf: url, encoding: .utf8) }
        guard let image = UIImage(contentsOfFile: url.path), let cg = image.cgImage else { throw SynapseError.message("Для этого формата доступно хранение и просмотр. Для ИИ добавь PDF, текст или фото страницы.") }
        let orientation = image.imageOrientation
        let cgOrientation: CGImagePropertyOrientation
        switch orientation {
        case .up: cgOrientation = .up; case .down: cgOrientation = .down
        case .left: cgOrientation = .left; case .right: cgOrientation = .right
        case .upMirrored: cgOrientation = .upMirrored; case .downMirrored: cgOrientation = .downMirrored
        case .leftMirrored: cgOrientation = .leftMirrored; case .rightMirrored: cgOrientation = .rightMirrored
        @unknown default: cgOrientation = .up
        }
        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate; request.recognitionLanguages = ["ru-RU", "en-US"]; request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: cg, orientation: cgOrientation).perform([request])
            let observations = request.results ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first }
            guard !lines.isEmpty else { throw SynapseError.message("Текст не найден. Попробуй более чёткое фото.") }
            let lowConfidence = lines.filter { $0.confidence < 0.65 }.count
            let body = lines.map(\.string).joined(separator: "\n")
            return lowConfidence > 0 ? "[Есть неуверенно распознанные строки — проверь текст]\n" + body : body
        }.value
    }
    static func subjectKey(_ s: String) -> String {
        let v = s.lowercased().replacingOccurrences(of:"ё",with:"е").filter(\.isLetter)
        if v.hasPrefix("рус") { return "русский" }
        if v.hasPrefix("англ") { return "английский" }
        if v.hasPrefix("матем") { return "математика" }
        if v.contains("истори") { return "история" }
        return v
    }

    static func pageNumber(_ s: String) -> Int? {
        guard let hit = s.lowercased().range(of: #"\b(?:стр(?:аниц[аеуы]?)?\.?|с\.)\s*\d{1,4}\b"#,options:.regularExpression) else { return nil }
        return Int(s[hit].filter(\.isNumber))
    }

    static func relevantText(subject: String, query: String, materials: [Material], linked: Bool = false) -> String {
        let key = subjectKey(subject)
        let page = pageNumber(query)
        let terms = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter {
            $0.first?.isNumber == true || ($0.count > 2 && !["стр","упр","параграф","решить","задание","прочитать","выполнить"].contains($0))
        })
        var best = [(Int,String)]()
        for m in materials where linked || (!key.isEmpty && subjectKey(m.subject) == key) {
            for section in m.text.components(separatedBy:"\n\n") where !section.isEmpty {
                let normalized = section.lowercased()
                let exactPage = page.map { normalized.hasPrefix("[страница \($0)]") } ?? false
                var score = exactPage ? 100 : 0
                var focus: String.Index?
                let words = normalized.split { !$0.isLetter && !$0.isNumber }
                for w in words where terms.contains(String(w)) {
                    if w.first?.isNumber == true {
                        if focus == nil { focus = w.startIndex }
                        score += 12
                    } else { score += 1 }
                }
                guard linked || score > 0 else { continue }
                if best.count >= 4, score <= best.last!.0 { continue }
                let offset = focus.map { normalized.distance(from:normalized.startIndex,to:$0) } ?? 0
                let excerpt = section.dropFirst(max(0,offset-340)).prefix(linked ? 3200 : 2100)
                best.append((score,"Источник: \(m.title)\n\(excerpt)"))
                best.sort { $0.0 > $1.0 }
                if best.count > 4 { best.removeLast() }
            }
        }
        return String(best.map(\.1).joined(separator:"\n\n").prefix(linked ? 6100 : 3900))
    }

    static func scan(_ url: URL, page: Int) async throws -> String {
        try await Task.detached(priority:.userInitiated) {
            guard page > 0, let pdf = PDFDocument(url:url), page <= pdf.pageCount, let p = pdf.page(at:page-1) else {
                throw SynapseError.message("В PDF нет этой страницы. Проверьте номер с учётом обложки.")
            }
            if let text = p.string, !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return text }
            guard let cg = p.thumbnail(of:CGSize(width:1550,height:2100),for:.mediaBox).cgImage else {
                throw SynapseError.message("Не удалось открыть страницу.")
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLanguages = ["ru-RU","en-US"]
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage:cg,options:[:]).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            guard !lines.isEmpty else { throw SynapseError.message("Не удалось прочитать страницу. Добавьте чёткое фото.") }
            return lines.joined(separator:"\n")
        }.value
    }
}
