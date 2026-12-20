# Codex API配置

**Codex API配置**是一款 macOS 菜单栏应用，用本地配置档切换 Codex 当前 provider 的 API 地址和 Bearer Token。它直接更新本机 `config.toml`，不运行代理，也不经由本应用转发 API 请求。

[English](README.en.md)

<p align="center">
  <img src="docs/assets/codex-api-config-screenshot.png" alt="Codex API配置应用界面" width="420">
</p>

## 功能

- 保存多组 API 配置，并在切换前选择配置档。
- 在同一配置档中保存多个 Bearer Token，使用下拉菜单选择当前 Token。
- `model_catalog_url` 根据 `base_url` 自动生成：移除末尾的 `/` 后追加 `/models`。
- 支持编辑 `config.toml` 路径，也可以用文件选择器选择配置文件。
- 只改写当前 provider 的 `base_url`、`model_catalog_url` 和 `experimental_bearer_token`。
- 切换前在配置文件旁创建备份；校验成功后以原子方式写回，并保留原文件权限。自动只保留上一次备份。
- 从菜单栏窗口退出应用。切换后可重开 Codex，再从侧边栏继续原聊天。

## 系统要求

- Intel Mac（`x86_64`）
- macOS 13 或更新版本
- 下载 DMG 安装包时不需要安装 Swift 或 Xcode。

当前发行版专为 Intel Mac 构建。应用最低系统版本为 macOS 13。
版本号记录在仓库根目录的 `VERSION`；以 `v1.2.3` 格式推送标签时，CI 会用标签设置安装包版本。

## 安装

1. 从 GitHub 仓库的 **Releases** 下载 `Codex-API-Config-macOS-Intel.dmg`。
2. 打开 DMG，将 `Codex API配置.app` 拖到“应用程序”文件夹。
3. 从“应用程序”打开 Codex API配置。
4. 首次启动时如果 macOS 提示无法验证开发者，请先确认下载来源和 `SHA256SUMS` 校验值。当前构建为本地签名，尚未使用 Developer ID 签名和 Apple 公证。确认信任后，先尝试打开应用，再到“系统设置 → 隐私与安全性”，在“安全性”区域点击“仍要打开”，最后按提示确认。参考 [Apple 的安全打开应用说明](https://support.apple.com/en-us/102445)。

也可以下载 ZIP 包，将其中的 `Codex API配置.app` 拖到“应用程序”。DMG 更适合普通安装。

### 从 GitHub Actions 获取构建产物

仓库的 **Actions → macOS Intel build** 工作流会在 [GitHub 提供的 macOS Intel runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) 上运行测试、构建安装包并生成 SHA-256 校验文件。运行产物会作为 workflow artifact 保留 30 天。要向用户发布长期可下载版本，请在 GitHub 创建 Release，并附上 DMG、ZIP 和 `SHA256SUMS`。

建议发布时使用版本标签，例如 `v0.1.0`。CI 会把标签中的版本号写入 app bundle；发布说明中应同时列出支持的 Intel 架构、最低 macOS 版本、签名状态和校验值。

## 使用

1. 从菜单栏打开 Codex API配置。
2. 检查 `config.toml` 路径。默认使用 `CODEX_HOME/config.toml`；未设置 `CODEX_HOME` 时使用 `~/.codex/config.toml`。路径会保存在当前 macOS 用户的应用偏好中。
3. 点击右上角 `+`，输入配置名称、`base_url` 和一个或多个 Token。点击保存图标保存配置档。
4. 用 Token 下拉菜单选择要写入的 Token，然后点击“写入并切换”。
5. 退出并重开 Codex，在侧边栏重新打开原聊天。Codex API配置不会替 Codex 重启进程。

配置档保存在 `~/.codex-config-switcher/profiles.json`。

## 配置文件要求

切换前，Codex API配置会检查配置文件结构。当前文件需要满足以下条件：

- 顶层必须且只能有一个字符串 `model_provider`。
- `[model_providers.<model_provider>]` 配置节必须且只能出现一次。
- 该配置节中必须各有且只有一个 `base_url`、`model_catalog_url` 和 `experimental_bearer_token` 字段。字段值须为可识别的单行 TOML 字符串。
- 配置文件须为普通本地文件，不能是符号链接。

应用不会自动创建缺失字段，也不会更换 `model_provider`。如果结构不符合要求，应用会停止写入并显示错误。

最小结构示例（请保留自己的 provider 名称和其他 Codex 设置；下面的 Token 只是占位文本）：

```toml
model_provider = "OpenAI"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "https://api.example.com/v1"
model_catalog_url = "https://api.example.com/v1/models"
experimental_bearer_token = "replace-with-your-token"
```

虽然应用会自动计算并写入 `model_catalog_url`，该键仍须事先存在于活动 provider 配置节中。应用不会验证远端服务是否可用，也不会发送测试请求。

## 安全与隐私

- Codex API配置不启动本地或远端代理，不向第三方发送配置内容，也不发起 API 网络请求。
- API Token 以明文 JSON 保存在 `~/.codex-config-switcher/profiles.json`；应用将目录权限设为 `700`、文件权限设为 `600`。这不是 Keychain 加密，拥有当前 macOS 用户权限的软件仍可能读取该文件。
- 修改前会在 `config.toml` 同一目录创建 `config.toml.backup-时间戳` 备份，备份权限为 `600`；应用会自动删除更早的备份，只保留上一次备份。
- 写入前会再次检查原文件内容；写回采用同目录临时文件和原子替换，并保留原文件权限。
- 应用只编辑当前 provider 的上述三个字段；其他配置行和注释会保留。
- 不要把包含真实 Token 的 `profiles.json`、配置备份或个人构建产物提交到公开仓库。仓库中的 `.gitignore` 已排除 `dist/` 和 Swift 构建目录。

## 构建与测试

本地构建需要 macOS、Swift 5.8 或更新版本，以及 Xcode 命令行工具。

```sh
swift test
./build-app.sh
```

构建脚本显式使用 `x86_64-apple-macosx13.0`，并在打包前检查二进制架构。产物写入 `dist/`：

- `Codex-API-Config-macOS-Intel.dmg`：拖放式安装包
- `Codex-API-Config-macOS-Intel.zip`：包含 `.app` 的 ZIP 包

应用图标由仓库内的 `Tools/MakeIcon.swift` 生成；打包使用 macOS 自带的 `sips`、`iconutil`、`codesign` 和 `hdiutil`。构建过程不下载图标或其他资源，并会同步更新 `docs/assets/codex-api-config-icon.png` 预览图。

## 常见问题

### 菜单栏里找不到 Codex API配置

应用是菜单栏工具，不会在 Dock 中显示窗口。检查菜单栏的双向箭头图标；退出可在应用窗口底部点击“退出”。

### 显示找不到或无法读取 provider

确认应用使用了 Codex 实际读取的 `config.toml` 路径；确认顶层 `model_provider` 和对应 `[model_providers.<名称>]` 配置节存在，且三个待更新字段均已写入。配置文件不符合要求时，应用会停止修改。

### 切换后 API 仍不可用

Codex API配置只写入本地配置，不会探测端点、判断 Token 有效性或重启 Codex。检查 `base_url`、所选 Token 和服务商对 Codex 接口格式的支持，然后重开 Codex。

### 恢复切换前的配置

先退出 Codex，再从 `config.toml` 同目录找到对应时间戳的 `config.toml.backup-*` 文件，将它复制回 `config.toml`。备份文件权限为 `600`，包含切换前的原始配置内容。

### 卸载和删除配置档

退出应用后，将“应用程序”中的 `Codex API配置.app` 移到废纸篓。配置档仍保存在 `~/.codex-config-switcher/`；若也要删除已保存的 Token，请确认不再需要这些数据后删除该目录。

## 签名与公证

默认构建使用 ad-hoc 本地签名，便于本机检查和运行，但不会消除其他 Mac 上的 Gatekeeper 首次启动提示。向公众发布并希望正常通过 Gatekeeper 检查，需要 Apple Developer ID Application 证书及 Apple 公证流程。构建脚本可通过 `DEVELOPER_ID_APPLICATION` 环境变量使用已安装的 Developer ID 身份签名；此仓库的 CI 不保存证书，也不代为公证。请勿把证书、私钥或公证密码提交到仓库。详情见 [Apple macOS 公证指南](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/)。

## 项目结构

```text
Sources/CodexConfigSwitcher/   SwiftUI 菜单栏应用和本地 TOML 编辑逻辑
Tests/CodexConfigSwitcherTests/ 配置编辑与配置档迁移测试
Tools/MakeIcon.swift           本地绘制应用图标
docs/assets/                   README 界面截图和图标资源
.github/workflows/             Intel 构建与测试工作流
build-app.sh                   构建、签名并打包 Intel 应用
```

## 许可证

本项目采用 [MIT License](LICENSE)。
