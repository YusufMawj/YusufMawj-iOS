import SwiftUI

@main
struct MawjApp: App {
    @StateObject private var store = Store()
    @StateObject private var player = PlayerModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(player)
                .environment(\.layoutDirection, .rightToLeft)
                .tint(Color(red: 0.9, green: 0.22, blue: 0.25))
        }
    }
}
