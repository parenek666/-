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
    static func relevantText(subject: String, query: String, materials: [Material], linked: Bool = false) -> String {
        let terms = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 })
        let candidates = materials.filter { linked || $0.subject == subject }.flatMap { m in
            m.text.components(separatedBy: "\n\n").map { part -> (String, Int) in
                let normalized = part.lowercased()
                let score = terms.reduce(0) { $0 + (normalized.contains($1) ? 1 : 0) }
                return ("Материал: \(m.title)\n\(part)", score)
            }
        }.filter { linked || $0.1 > 0 }.sorted { $0.1 > $1.1 }
        return String(candidates.prefix(3).map(\.0).joined(separator: "\n\n").prefix(linked ? 6000 : 2800))
    }
}
