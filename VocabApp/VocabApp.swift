import SwiftUI

@main
struct VocabApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(store).preferredColorScheme(.dark).tint(.teal) }
    }
}
