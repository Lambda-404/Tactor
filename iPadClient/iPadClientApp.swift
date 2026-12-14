import SwiftUI

@main
struct iPadClientApp: App {
    @AppStorage(TactorAppearanceMode.storageKey) private var appearanceRaw = TactorAppearanceMode.system.rawValue

    private var resolvedColorScheme: ColorScheme? {
        #if DEBUG
        if let env = ProcessInfo.processInfo.environment["VPAD_APPEARANCE"]?.lowercased(),
           let forced = TactorAppearanceMode(rawValue: env) {
            return forced.colorScheme
        }
        #endif
        return (TactorAppearanceMode(rawValue: appearanceRaw) ?? .system).colorScheme
    }

    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .preferredColorScheme(resolvedColorScheme)
        }
    }
}
