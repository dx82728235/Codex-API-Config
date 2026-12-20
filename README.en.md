# Codex API配置

**Codex API配置** is a macOS menu bar app for switching the API endpoint and Bearer Token used by the active Codex provider. It edits the local `config.toml` directly. It does not run a proxy or forward API requests.

[简体中文](README.md)

<p align="center">
  <img src="docs/assets/codex-api-config-screenshot.png" alt="Codex API配置 app interface" width="420">
</p>

## Features

- Save and switch between endpoint profiles.
- Store multiple Bearer Tokens in each profile and choose one from a menu.
- Derive `model_catalog_url` from `base_url` by removing trailing slashes and appending `/models`.
- Edit the `config.toml` path or choose a file with the file picker.
- Update only `base_url`, `model_catalog_url`, and `experimental_bearer_token` for the active provider.
- Create a backup before writing, verify the update, replace the file atomically, and preserve its permissions. Only the previous backup is retained automatically.
- Quit from the menu bar window. After switching, restart Codex and reopen the same conversation from its sidebar.

## Requirements

- Intel Mac (`x86_64`)
- macOS 13 or later
- Swift or Xcode is not required to install a prebuilt DMG.

The current release is built for Intel Macs and has a macOS 13 minimum deployment target.
The version is recorded in the root `VERSION` file. When a `v1.2.3` tag is pushed, CI uses that tag as the packaged app version.

## Install

1. Download `Codex-API-Config-macOS-Intel.dmg` from the repository’s **Releases** page.
2. Open the DMG and drag `Codex API配置.app` to Applications.
3. Open Codex API配置 from Applications.
4. The current build is ad-hoc signed and is not signed with a Developer ID or notarized. If macOS warns that it cannot verify the developer, verify the download source and `SHA256SUMS` first. If you trust the build, try opening the app once, then open **System Settings → Privacy & Security** and click **Open Anyway** in the Security section. Confirm the final prompt. See [Apple’s safe app opening guidance](https://support.apple.com/en-us/102445).

You can also use the ZIP archive, but the DMG is the recommended installer.

### Downloading CI builds

The **Actions → macOS Intel build** workflow runs tests and packages the app on a [GitHub-hosted Intel macOS runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners). It also creates a SHA-256 checksum file. Workflow artifacts are retained for 30 days. To publish a long-lived download, create a GitHub Release and attach the DMG, ZIP, and `SHA256SUMS`.

Use version tags such as `v0.1.0` for releases. CI writes the tag version into the app bundle. Release notes should list the supported architecture, minimum macOS version, signing status, and checksums.

## Use

1. Open Codex API配置 from the menu bar.
2. Check the `config.toml` path. By default, the app uses `CODEX_HOME/config.toml`, or `~/.codex/config.toml` when `CODEX_HOME` is unset. The selected path is saved in the current macOS user’s app preferences.
3. Click `+`, enter a profile name, `base_url`, and one or more Tokens. Click the save icon to store the profile.
4. Select the Token to use, then click **写入并切换** (Write and switch).
5. Quit and reopen Codex, then reopen the original conversation from the sidebar. Codex API配置 does not restart Codex for you.

Profiles are stored in `~/.codex-config-switcher/profiles.json`.

## Configuration requirements

Before writing, Codex API配置 validates the configuration file. It currently requires:

- Exactly one top-level string `model_provider`.
- Exactly one `[model_providers.<model_provider>]` table.
- Exactly one each of `base_url`, `model_catalog_url`, and `experimental_bearer_token` in that table. Values must be single-line TOML strings the app can parse.
- A regular local file, not a symbolic link.

The app does not create missing keys or change `model_provider`. It stops and reports an error if the file does not match these requirements.

Minimal example (keep your own provider name and other Codex settings; the Token below is a placeholder):

```toml
model_provider = "OpenAI"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "https://api.example.com/v1"
model_catalog_url = "https://api.example.com/v1/models"
experimental_bearer_token = "replace-with-your-token"
```

The app derives and writes `model_catalog_url`, but that key must already exist in the active provider table. The app does not check whether a remote service is available or send test requests.

## Security and privacy

- The app does not start a local or remote proxy, send configuration data to a third party, or make API requests.
- Tokens are stored as plain text in `~/.codex-config-switcher/profiles.json`. The app sets the directory to mode `700` and the file to mode `600`. This is not Keychain encryption; software running as the current macOS user may still be able to read the file.
- Before editing, the app creates a `config.toml.backup-TIMESTAMP` file beside the original with mode `600`. Only the previous backup is retained automatically; older backups are removed.
- The app checks the original file before writing, uses a temporary file and atomic replacement, and preserves the original file’s permissions.
- Only the three active-provider fields listed above are changed; other settings and comments are preserved.
- Never commit real Tokens, `profiles.json`, configuration backups, or personal build artifacts. `.gitignore` excludes `dist/` and Swift build directories.

## Build and test

Build locally on macOS with Swift 5.8 or later and Xcode Command Line Tools installed.

```sh
swift test
./build-app.sh
```

The build script explicitly targets `x86_64-apple-macosx13.0` and checks the binary architecture before packaging. It writes these files to `dist/`:

- `Codex-API-Config-macOS-Intel.dmg`: drag-and-drop installer
- `Codex-API-Config-macOS-Intel.zip`: ZIP containing the app bundle

The app icon is generated locally by `Tools/MakeIcon.swift`. Packaging uses macOS tools (`sips`, `iconutil`, `codesign`, and `hdiutil`), updates the preview at `docs/assets/codex-api-config-icon.png`, and downloads no assets.

## Troubleshooting

### The app is missing from the menu bar

The app currently uses a Chinese interface. It is a menu bar app and does not show a Dock window. Look for the two-way arrow icon in the menu bar. To quit, click **退出** (Quit) at the bottom of the app window.

### The provider cannot be read

Check that Codex API配置 points to the same `config.toml` Codex uses. The top-level `model_provider`, its matching `[model_providers.<name>]` table, and all three fields to update must exist. The app stops without editing a file that does not meet these requirements.

### The API does not work after switching

Codex API配置 only updates the local config. It does not probe endpoints, validate Token credentials, or restart Codex. Check the `base_url`, selected Token, and the provider’s support for Codex’s API format, then restart Codex.

### Restore the previous configuration

Quit Codex first. In the same folder as `config.toml`, find the matching `config.toml.backup-*` file and copy it back to `config.toml`. The backup is set to mode `600` and contains the original configuration bytes.

### Uninstall and remove saved profiles

Quit the app and move `Codex API配置.app` from Applications to Trash. Profiles remain in `~/.codex-config-switcher/`. If you also want to remove saved Tokens, delete that folder after confirming you no longer need its contents.

## Signing and notarization

The default build uses an ad-hoc local signature. This is useful for local inspection, but it does not remove Gatekeeper’s first-launch warning on other Macs. Public distribution without that warning requires an Apple Developer ID Application certificate and Apple notarization. The build script accepts an installed signing identity through `DEVELOPER_ID_APPLICATION`; this repository’s CI does not store certificates or notarization credentials. Never commit certificates, private keys, or notarization passwords. See [Apple’s notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/).

## Repository layout

```text
Sources/CodexConfigSwitcher/    SwiftUI menu bar app and local TOML editor
Tests/CodexConfigSwitcherTests/ Profile migration and config editor tests
Tools/MakeIcon.swift            Local app icon generator
docs/assets/                    README screenshots and icon assets
.github/workflows/              Intel build and test workflow
build-app.sh                    Build, sign, and package the Intel app
```

## License

This project is licensed under the [MIT License](LICENSE).
