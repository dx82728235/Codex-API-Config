import SwiftUI

@main
struct CodexConfigSwitcherApp: App {
    var body: some Scene {
        MenuBarExtra("Codex API配置", systemImage: "arrow.left.arrow.right") {
            SwitcherView()
                .frame(width: 470, height: 700)
        }
        .menuBarExtraStyle(.window)
    }
}
