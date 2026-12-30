import SwiftData
import SwiftUI

@main
public struct TakalApp: App {
    @State private var container = AppContainer()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .modelContainer(container.modelContainer)
        }
    }
}
