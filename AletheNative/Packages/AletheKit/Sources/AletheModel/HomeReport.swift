import Foundation

public enum HomeReport {
    public static let issues = "https://github.com/Kc1t/alethe-agents-mac/issues"
    private static let maximumURLLength = 6000
    private static let initialTextLimit = 1200

    public static func url(text: String, steps: String, version: String, fallback: String,
                           idea: Bool = false) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var limit = initialTextLimit
        while limit > 0 {
            var components = URLComponents(string: issues + "/new")
            var items = [URLQueryItem(name: "template", value: idea ? "feature_request.yml" : "bug_report.yml")]
            items.append(URLQueryItem(name: idea ? "problem" : "what-happened", value: String(trimmed.prefix(limit))))
            if !idea {
                let repeatText = steps.trimmingCharacters(in: .whitespacesAndNewlines)
                let boundedSteps = String((repeatText.isEmpty ? fallback : repeatText).prefix(limit))
                items += [URLQueryItem(name: "steps", value: boundedSteps),
                          URLQueryItem(name: "version", value: String(version.prefix(80))),
                          URLQueryItem(name: "os", value: "macOS")]
            }
            components?.queryItems = items
            if let url = components?.url, url.absoluteString.count < maximumURLLength { return url }
            limit /= 2
        }
        return nil
    }
}
