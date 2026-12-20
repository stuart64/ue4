import SwiftUI

@main
struct FerricApp: App {
    @StateObject private var music = MusicController()
    @StateObject private var deck = DeckAnimator()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(music)
                .environmentObject(deck)
                .environmentObject(music.breaks)
                .preferredColorScheme(.dark)
                .onAppear { deck.music = music }
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static let ferricAccent = Color(hex: 0xFF5A1F)
    static let ferricRed = Color(hex: 0xD8341A)
    static let ferricInk = Color(hex: 0x1B1A18)
    static let ferricGround = Color(hex: 0x1A120E)
}
