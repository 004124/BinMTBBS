import SwiftUI
import UIKit

@main
struct BinMTBBSApp: App {
    @StateObject private var app = AppState.shared
    @AppStorage("mtbbs.appearance") private var appearance: String = "system"

    init() {
        Self.configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .tint(.mtAccent)
                .preferredColorScheme(colorScheme)
        }
    }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    static func configureAppearance() {
        if #available(iOS 26.0, *) {
            // iOS 26 起使用系统默认 Liquid Glass 外观，不覆盖 TabBar / NavigationBar，
            // 否则自定义 UITabBarAppearance 会让系统液态玻璃失效。
            return
        }
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        tabAppearance.backgroundEffect = UIBlurEffect(style: .systemChromeMaterial)
        tabAppearance.shadowColor = UIColor.separator.withAlphaComponent(0.35)
        UITabBar.appearance().standardAppearance = tabAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        }
        UITabBar.appearance().unselectedItemTintColor = UIColor.secondaryLabel

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithTransparentBackground()
        navAppearance.backgroundEffect = UIBlurEffect(style: .systemThinMaterial)
        navAppearance.shadowColor = .clear
        navAppearance.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 16.5, weight: .semibold)]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
    }
}
