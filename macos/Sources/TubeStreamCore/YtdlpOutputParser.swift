import Foundation

public enum YtdlpEvent: Equatable, Sendable {
    case destination(path: String, title: String)
    case merging(path: String, title: String)
    case extractingAudio(path: String, title: String)
    case progress(percent: Double?, detail: String)
}

public enum YtdlpOutputParser {
    public static func parse(line: String) -> YtdlpEvent? {
        if let range = line.range(of: "[download] Destination: ") {
            let path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return .destination(path: path, title: title)
        }
        if let range = line.range(of: "[Merger] Merging formats into \"") {
            var path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if path.hasSuffix("\"") { path.removeLast() }
            let title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return .merging(path: path, title: title)
        }
        if let range = line.range(of: "[ExtractAudio] Destination: ") {
            let path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return .extractingAudio(path: path, title: title)
        }
        if line.contains("[download]") && line.contains("%") {
            var percent: Double?
            if let pctRange = line.range(of: #"\d+(\.\d+)?%"#, options: .regularExpression) {
                let pctStr = String(line[pctRange]).replacingOccurrences(of: "%", with: "")
                percent = Double(pctStr)
            }
            let detail = line.replacingOccurrences(of: "[download]", with: "").trimmingCharacters(in: .whitespaces)
            return .progress(percent: percent, detail: detail)
        }
        return nil
    }
}
