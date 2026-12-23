import SwiftUI

@main
struct TarjumanApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.floating)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .onAppear { model.start() }
        }
    }
}
