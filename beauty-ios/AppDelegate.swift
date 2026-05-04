import UIKit
import BNBSdkApi

// MARK: - Legacy UIKit App Delegate
// NOTE: This file is kept for reference only. The app now uses SwiftUI exclusively.
// The main entry point is SwiftUI/BeautyApp.swift with @main attribute.
// 
// To switch back to UIKit version:
// 1. Uncomment @UIApplicationMain below
// 2. Comment out @main in SwiftUI/BeautyApp.swift
// 3. Add UIMainStoryboardFile key pointing to "Main" in Info.plist

// @UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {
    
    var window: UIWindow?
    
    func application(_
        application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        BanubaSdkManager.initialize(
            resourcePath: [Bundle.main.bundlePath + "/bnb-resources",
                           Bundle.main.bundlePath + "/effects"],
            clientTokenString: banubaClientToken
        )
        
        // Setup navigation controller with HomeViewController as root
        setupRootViewController()
        
        return true
    }
    
    private func setupRootViewController() {
        window = UIWindow(frame: UIScreen.main.bounds)
        
        let homeViewController = HomeViewController()
        let navigationController = UINavigationController(rootViewController: homeViewController)
        
        window?.rootViewController = navigationController
        window?.makeKeyAndVisible()
    }
}

