import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @AppStorage("mtbbs.appearance") private var appearance: String = "system"

    var body: some View {
        ZStack(alignment: .top) {
            if app.isBootstrapping {
                LaunchView()
                    .transition(.opacity)
            } else {
                TabView(selection: $app.selectedTab) {
                    NavigationStack {
                        DockHost {
                            HomeView().withAppDestinations()
                        }
                        .toolbar(.hidden, for: .tabBar)
                    }
                    .tabItem { Label("首页", systemImage: "house.fill") }
                    .tag(AppTab.home)

                    NavigationStack {
                        DockHost {
                            ForumsView().withAppDestinations()
                        }
                        .toolbar(.hidden, for: .tabBar)
                    }
                    .tabItem { Label("版块", systemImage: "square.grid.2x2.fill") }
                    .tag(AppTab.forums)

                    NavigationStack {
                        DockHost {
                            MessagesView().withAppDestinations()
                        }
                        .toolbar(.hidden, for: .tabBar)
                    }
                    .tabItem { Label("消息", systemImage: "bubble.left.and.bubble.right.fill") }
                    .tag(AppTab.messages)

                    NavigationStack {
                        DockHost {
                            ProfileView().withAppDestinations()
                        }
                        .toolbar(.hidden, for: .tabBar)
                    }
                    .tabItem { Label("我的", systemImage: "person.crop.circle.fill") }
                    .tag(AppTab.profile)
                }
                .tint(.mtAccent)
            }

            if let toast = app.toast {
                ToastView(message: toast)
                    .padding(.top, 6)
                    .zIndex(20)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: app.toast)
        .animation(.easeInOut(duration: 0.25), value: app.isBootstrapping)
        .background(Color.mtBackground.ignoresSafeArea())
        .sheet(isPresented: $app.showLogin, onDismiss: { app.loginReason = nil }) {
            LoginView(reason: app.loginReason)
                .environmentObject(app)
        }
        .sheet(item: $app.webRoute) { route in
            NavigationStack {
                AppRouteView(route: route)
                    .withAppDestinations()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("关闭") { app.webRoute = nil }
                        }
                    }
            }
            .environmentObject(app)
        }
        .environment(\.openURL, OpenURLAction { url in
            app.handleURL(url)
            return .handled
        })
        .task {
            await app.bootstrap()
            app.applyDebugLaunchRoute()
        }
        .onChange(of: app.selectedTab) { tab in
            if tab == .messages {
                Task { await app.refreshBadges() }
            }
        }
    }
}

struct LaunchView: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            Color.mtBackground.ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.mtAccentGradient)
                        .frame(width: 92, height: 92)
                        .shadow(color: Color.mtAccent.opacity(0.32), radius: 22, x: 0, y: 12)
                    Text("MT")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }
                .scaleEffect(animate ? 1 : 0.88)
                .opacity(animate ? 1 : 0.6)
                VStack(spacing: 6) {
                    Text("MT论坛")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(Color.mtText)
                    Text("原生社区客户端")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.mtSecondary)
                }
                ProgressView()
                    .tint(.mtAccent)
                    .padding(.top, 10)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { animate = true }
        }
    }
}
