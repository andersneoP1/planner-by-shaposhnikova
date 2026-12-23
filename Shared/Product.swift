import Foundation
import ActivityKit

enum Product {
    static func setting(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    static var name: String { setting("CFBundleDisplayName") }
    static var group: UserDefaults? {
        guard setting("GroupCapable") == "YES" else { return nil }
        return UserDefaults(suiteName: setting("GroupID"))
    }
    static func url(_ route: String) -> URL? { URL(string: "\(setting("URLScheme"))://\(route)") }
}

func localized(_ key: String) -> String {
    let code = UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "system"
    if code != "system", let path = Bundle.main.path(forResource: code, ofType: "lproj"),
        let bundle = Bundle(path: path)
    {
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
    return Bundle.main.localizedString(forKey: key, value: nil, table: nil)
}

struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var end: Date?
        var left: Int
    }
    var phase: String
}

struct PublicEntry: Codable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var date: Date?
    var done: Bool
    var fraction: Double
}

struct WidgetData: Codable, Sendable {
    static let key = "widget-day"
    var date = Date()
    var tasks: [PublicEntry] = []
    var habits: [PublicEntry] = []
    var goals: [PublicEntry] = []
    var events: [PublicEntry] = []
    var taskCount = 0
    var doneCount = 0
    var next: PublicEntry?
    var minutes = 0
    var language = "system"
}
