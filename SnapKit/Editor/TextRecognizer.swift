import CoreGraphics
import Foundation
import Vision

/// 本地文字识别：只做整图识别，返回按行排好的纯文本，不提供选择或二次编辑。
enum TextRecognizer {
    static func recognize(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            // 个别系统缺少中文语言资源时退回自动语言，仍然保持本地识别。
            request.recognitionLanguages = []
            request.usesLanguageCorrection = false
            do {
                try handler.perform([request])
            } catch {
                return ""
            }
        }

        let items: [(text: String, box: CGRect)] = (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return (text, observation.boundingBox)
        }
        guard !items.isEmpty else { return "" }

        // 按行聚合：同一水平线的文字从左到右，行与行从上到下。
        var rows: [[(text: String, box: CGRect)]] = []
        for item in items.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let last = rows.indices.last {
                let reference = rows[last][0].box
                let tolerance = max(0.008, min(reference.height, item.box.height) * 0.55)
                if abs(reference.midY - item.box.midY) <= tolerance {
                    rows[last].append(item)
                    continue
                }
            }
            rows.append([item])
        }

        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }
                .map(\.text)
                .joined(separator: " ")
        }.joined(separator: "\n")
    }
}
