import SwiftUI

@main
struct SportyTVApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var catalog = CatalogService()
    @StateObject private var library = LibraryStore()
    @StateObject private var downloads = DownloadManager()
    @State private var showIntro = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environmentObject(store)
                    .environmentObject(catalog)
                    .environmentObject(library)
                    .environmentObject(downloads)
                    .environment(\.layoutDirection, .rightToLeft)
                    .onAppear { store.start() }

                if showIntro && (store.remote.introEnabled ?? true) {
                    IntroView(soundAllowed: store.remote.introSoundEnabled ?? true) {
                        showIntro = false
                    }
                    .zIndex(999)
                    .transition(.opacity)
                }
            }
        }
    }
}
