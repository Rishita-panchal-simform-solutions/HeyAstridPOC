import SwiftUI
import BNBSdkApi

@main
struct HeyAstridPOCApp: App {
    
    init() {
        // Initialize Banuba SDK
        BanubaSdkManager.initialize(
            resourcePath: [Bundle.main.bundlePath + "/bnb-resources",
                           Bundle.main.bundlePath + "/effects"],
            clientTokenString: banubaClientToken
        )
    }
    
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                HomeView()
            }
        }
    }
}
