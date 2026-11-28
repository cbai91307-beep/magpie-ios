import SwiftUI

@main
struct MagpieApp: App {
    @StateObject private var gateway = GatewayState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(gateway)
        }
    }
}
