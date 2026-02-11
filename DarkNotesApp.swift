import SwiftUI

@main
struct DarkNotesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 500, minHeight: 600)
        }
        .windowStyle(.titleBar)
    }
}

