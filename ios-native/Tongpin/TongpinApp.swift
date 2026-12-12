import SwiftUI

@main
struct TongpinApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.light)
                .tint(.coral)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("consent_v1") private var consentAt: Double = 0

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            if consentAt == 0 {
                ConsentView()
            } else if model.isLoggedIn {
                MainTabs()
            } else {
                AuthView()
            }
            if let toast = model.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.ink.opacity(0.92)))
                        .padding(.bottom, 90)
                        .transition(.opacity)
                }
                .animation(.easeInOut(duration: 0.2), value: model.toast)
            }
        }
    }
}

struct MainTabs: View {
    @EnvironmentObject var model: AppModel
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            MapScreen()
                .tabItem { Label("位置", systemImage: "location.circle") }
                .tag(0)
            LogScreen()
                .tabItem { Label("报备", systemImage: "list.bullet") }
                .tag(1)
            ChatScreen()
                .tabItem { Label("消息", systemImage: "envelope") }
                .tag(2)
            MeScreen()
                .tabItem { Label("我的", systemImage: "person") }
                .tag(3)
        }
        .onAppear {
            model.startLocation()
            Task { await model.refresh(force: true) }
        }
    }
}
