import Foundation

public enum TubeStreamWebScript {
    public static func loadRawScript() -> String {
        if let mainURL = Bundle.main.url(forResource: "web-inject", withExtension: "js"),
           let script = try? String(contentsOf: mainURL, encoding: .utf8) {
            return script
        }
        if let moduleURL = Bundle.module.url(forResource: "web-inject", withExtension: "js"),
           let script = try? String(contentsOf: moduleURL, encoding: .utf8) {
            return script
        }
        return ""
    }

    public static func makeUserScript(tabRawValue: Int) -> String {
        "window.__tubeStreamTab = \(tabRawValue);\n" + loadRawScript()
    }
}
