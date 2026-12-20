import SwiftUI
import AppKit

struct SwitcherView: View {
    @State private var profiles: [EndpointProfile] = []
    @State private var selectedID: UUID?
    @State private var activeProvider = "读取中…"
    @State private var message: String?
    @State private var isError = false
    @State private var store: ProfileStore?
    @State private var configPath = ""

    private let configPathPreference = "api-switcher.config-path"
    private var selectedIndex: Int? { profiles.firstIndex(where: { $0.id == selectedID }) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Codex API配置").font(.title2.weight(.semibold))
                    Text("直接更新本机 config.toml，不经过代理").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { addProfile() } label: { Image(systemName: "plus") }
                    .help("添加配置")
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    configPathSection

                    if profiles.isEmpty {
                        VStack(spacing: 7) {
                            Image(systemName: "point.3.connected.trianglepath.dotted").font(.title2).foregroundStyle(.secondary)
                            Text("还没有配置档").font(.headline)
                            Text("点击右上角 +，添加一组 API 端点。").font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, minHeight: 90)
                    } else {
                        profileSection
                    }

                    if let message {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(isError ? .red : .green)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.trailing, 4)
            }

            Divider()
            HStack {
                Spacer()
                Button("退出") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(16)
        .task { loadStore() }
    }

    private var configPathSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("config.toml 路径").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField("~/.codex/config.toml", text: $configPath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                Button("选择…") { chooseConfigFile() }
                Button { verifyConfigPath() } label: { Image(systemName: "arrow.clockwise") }
                    .help("读取所填路径")
            }
            Text("当前 provider：" + activeProvider)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var profileSection: some View {
        HStack(spacing: 8) {
            Picker("配置档", selection: Binding(get: { selectedID }, set: { selectedID = $0 })) {
                ForEach(profiles) { profile in Text(profile.name).tag(Optional(profile.id)) }
            }
            .labelsHidden()
            Button { saveProfile() } label: { Image(systemName: "square.and.arrow.down") }
                .help("保存当前配置档")
            Button(role: .destructive) { deleteProfile() } label: { Image(systemName: "trash") }
                .help("删除当前配置档")
        }

        Group {
            field("名称", placeholder: "例如：官方 / 公司 API", keyPath: \.name)
            field("base_url", placeholder: "https://api.example.com/v1", keyPath: \.baseURL)
            VStack(alignment: .leading, spacing: 4) {
                Text("model_catalog_url").font(.caption).foregroundStyle(.secondary)
                Text(selectedProfile?.modelCatalogURL ?? "base_url + /models")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
            }
            tokenSection
        }

        Divider()
        HStack {
            Spacer()
            Button("写入并切换") { activate() }
                .buttonStyle(.borderedProminent)
                .disabled(selectedIndex == nil)
        }
        Text("只会把所选 token 写入 config.toml。完成后退出并重开 Codex，再从侧边栏打开原聊天。")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var selectedProfile: EndpointProfile? {
        guard let index = selectedIndex else { return nil }
        return profiles[index]
    }

    private var tokenSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("experimental_bearer_token").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Picker("Token", selection: tokenIndexBinding) {
                    if let profile = selectedProfile {
                        ForEach(profile.bearerTokens.indices, id: \.self) { index in
                            Text(tokenLabel(profile.bearerTokens[index], index: index)).tag(index)
                        }
                    }
                }
                .labelsHidden()
                Button { addToken() } label: { Image(systemName: "plus") }
                    .help("添加 token")
                Button(role: .destructive) { deleteToken() } label: { Image(systemName: "minus") }
                    .disabled((selectedProfile?.bearerTokens.count ?? 0) <= 1)
                    .help("删除所选 token")
            }
            SecureField("API Key / Bearer Token", text: selectedTokenBinding)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func tokenLabel(_ token: String, index: Int) -> String {
        let suffix = String(token.suffix(4))
        return suffix.isEmpty ? "Token \(index + 1) · 空" : "Token \(index + 1) ····\(suffix)"
    }

    private var tokenIndexBinding: Binding<Int> {
        Binding(
            get: { selectedProfile?.selectedTokenIndex ?? 0 },
            set: { value in
                guard let i = selectedIndex, profiles[i].bearerTokens.indices.contains(value) else { return }
                profiles[i].selectedTokenIndex = value
            }
        )
    }

    private var selectedTokenBinding: Binding<String> {
        Binding(
            get: { selectedProfile?.selectedBearerToken ?? "" },
            set: { value in
                guard let i = selectedIndex, profiles[i].bearerTokens.indices.contains(profiles[i].selectedTokenIndex) else { return }
                profiles[i].bearerTokens[profiles[i].selectedTokenIndex] = value
            }
        )
    }

    private func field(_ title: String, placeholder: String, keyPath: WritableKeyPath<EndpointProfile, String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(placeholder, text: binding(keyPath)).textFieldStyle(.roundedBorder)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<EndpointProfile, String>) -> Binding<String> {
        Binding(
            get: { guard let i = selectedIndex else { return "" }; return profiles[i][keyPath: keyPath] },
            set: { value in guard let i = selectedIndex else { return }; profiles[i][keyPath: keyPath] = value }
        )
    }

    private func loadStore() {
        do {
            let newStore = try ProfileStore()
            store = newStore
            profiles = try newStore.load()
            selectedID = profiles.first?.id
            if let savedPath = UserDefaults.standard.string(forKey: configPathPreference), !savedPath.isEmpty {
                configPath = savedPath
            } else {
                configPath = try ConfigEditor().configURL.path
            }
            verifyConfigPath(showSuccess: false)
            if profiles.isEmpty && !isError { message = "添加配置后即可切换。API Key 仅保存在本机权限受限的文件中。" }
        } catch { report(error) }
    }

    private func addProfile() {
        let item = EndpointProfile(name: "新配置", baseURL: "")
        profiles.append(item)
        selectedID = item.id
        message = "填写端点和 token 后，点击保存按钮保存配置档。"
        isError = false
    }

    private func addToken() {
        guard let index = selectedIndex else { return }
        profiles[index].bearerTokens.append("")
        profiles[index].selectedTokenIndex = profiles[index].bearerTokens.count - 1
    }

    private func deleteToken() {
        guard let index = selectedIndex, profiles[index].bearerTokens.count > 1 else { return }
        let removed = profiles[index].selectedTokenIndex
        profiles[index].bearerTokens.remove(at: removed)
        profiles[index].selectedTokenIndex = min(removed, profiles[index].bearerTokens.count - 1)
    }

    private func saveProfile() {
        guard let store else { report(SwitcherError.system("本地配置存储尚未初始化。")); return }
        do {
            try store.save(profiles)
            message = "配置档已保存到本机。"
            isError = false
        } catch { report(error) }
    }

    private func deleteProfile() {
        guard let index = selectedIndex else { return }
        profiles.remove(at: index)
        selectedID = profiles.first?.id
        saveProfile()
    }

    private func chooseConfigFile() {
        let panel = NSOpenPanel()
        panel.title = "选择 Codex config.toml"
        panel.message = "选择要由“Codex API配置”更新的本地配置文件。"
        panel.allowedContentTypes = [.plainText]
        panel.allowsOtherFileTypes = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        if let editor = try? ConfigEditor(configPath: configPath) {
            panel.directoryURL = editor.configURL.deletingLastPathComponent()
            panel.nameFieldStringValue = editor.configURL.lastPathComponent
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        configPath = url.path
        verifyConfigPath()
    }

    private func verifyConfigPath(showSuccess: Bool = true) {
        do {
            let editor = try ConfigEditor(configPath: configPath)
            activeProvider = try editor.activeProviderID()
            configPath = editor.configURL.path
            UserDefaults.standard.set(configPath, forKey: configPathPreference)
            if showSuccess {
                message = "已使用所填配置路径。"
                isError = false
            }
        } catch {
            activeProvider = "无法读取"
            report(error)
        }
    }

    private func activate() {
        guard let index = selectedIndex else { return }
        do {
            guard let store else { throw SwitcherError.system("本地配置存储尚未初始化。") }
            try store.save(profiles)
            let editor = try ConfigEditor(configPath: configPath)
            let backup = try editor.activate(profiles[index])
            activeProvider = try editor.activeProviderID()
            configPath = editor.configURL.path
            UserDefaults.standard.set(configPath, forKey: configPathPreference)
            message = "已切换并备份原配置：\(backup.path)。退出并重开 Codex，然后从侧边栏打开原聊天。"
            isError = false
        } catch { report(error) }
    }

    private func report(_ error: Error) {
        message = error.localizedDescription
        isError = true
    }
}
