import AppIntents
import Foundation

struct WidgetAction: AppIntent {
    static var title: LocalizedStringResource { "Check off" }
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Entry") var key: String
    @Parameter(title: "Date") var day: Date

    init() {}
    init(id: UUID, day: Date) {
        key = id.uuidString
        self.day = day
    }

    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
            let app = try await Planner.forIntent()
            if let id = UUID(uuidString: key) { try await app.fromWidget(id, day: day) }
        #else
            // Foreground intents normally run in the app. Preserve the request if routed through the extension.
            Product.group?.set(["id": key, "day": day.ISO8601Format()], forKey: "pendingAction")
        #endif
        return .result()
    }
}
