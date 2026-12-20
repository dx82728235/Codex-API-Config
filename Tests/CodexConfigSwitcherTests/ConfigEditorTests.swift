import XCTest
import Darwin
@testable import CodexConfigSwitcher

final class ConfigEditorTests: XCTestCase {
    func testSwitchUpdatesOnlyThreeActiveProviderValuesAndMakesPrivateBackup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = directory.appendingPathComponent("config.toml")
        let original = #"""
model_provider = "OpenAI"
model = "gpt-test"

[model_providers.OpenAI]
name = "official" # preserve this comment
base_url = "https://old.example/v1" # keep inline comment
model_catalog_url = "https://old.example/catalog"
experimental_bearer_token = "old-token"

[model_providers.Other]
base_url = "https://other.example/v1"
model_catalog_url = "https://other.example/catalog"
experimental_bearer_token = "other-token"
"""#
        try Data(original.utf8).write(to: config)
        XCTAssertEqual(chmod(config.path, 0o640), 0)
        let profile = EndpointProfile(name: "new", baseURL: "https://new.example/v1", bearerTokens: ["key-\"secret"])

        let backup = try ConfigEditor(configURL: config).activate(profile)
        let result = try String(contentsOf: config, encoding: .utf8)
        XCTAssertTrue(result.contains("base_url = \"https://new.example/v1\" # keep inline comment"))
        XCTAssertTrue(result.contains("experimental_bearer_token = \"key-\\\"secret\""))
        XCTAssertTrue(result.contains("model_catalog_url = \"https://new.example/v1/models\""))
        XCTAssertTrue(result.contains("[model_providers.Other]\nbase_url = \"https://other.example/v1\""))
        XCTAssertTrue(result.contains("model = \"gpt-test\""))
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), original)
        XCTAssertEqual(try fileMode(config), 0o640)
        XCTAssertEqual(try fileMode(backup), 0o600)
        XCTAssertEqual(try ConfigEditor(configURL: config).activeProviderID(), "OpenAI")
    }

    func testSuccessfulSwitchKeepsOnlyTheLatestBackup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = directory.appendingPathComponent("config.toml")
        let original = #"""
model_provider = "OpenAI"
[model_providers.OpenAI]
base_url = "https://old.example/v1"
model_catalog_url = "https://old.example/v1/models"
experimental_bearer_token = "old"
"""#
        try Data(original.utf8).write(to: config)

        for index in 0..<2 {
            let baseURL = "https://endpoint-\(index).example/v1"
            try ConfigEditor(configURL: config).activate(EndpointProfile(name: "profile", baseURL: baseURL, bearerTokens: ["token"]))
        }

        let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("config.toml.backup-") }
        XCTAssertEqual(backups.count, 1)
    }

    func testDuplicateTargetFieldFailsWithoutChangingConfig() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = directory.appendingPathComponent("config.toml")
        let original = #"""
model_provider = "OpenAI"
[model_providers.OpenAI]
base_url = "https://old.example/v1"
base_url = "https://duplicate.example/v1"
model_catalog_url = "https://old.example/catalog"
experimental_bearer_token = "old"
"""#
        try Data(original.utf8).write(to: config)
        let profile = EndpointProfile(name: "new", baseURL: "https://new.example/v1", bearerTokens: ["new"])

        XCTAssertThrowsError(try ConfigEditor(configURL: config).activate(profile))
        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["config.toml"])
    }

    func testMultilineTargetStringFailsWithoutChangingConfig() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = directory.appendingPathComponent("config.toml")
        let original = [
            "model_provider = \"OpenAI\"",
            "[model_providers.OpenAI]",
            "base_url = \"\"\"https://old.example/v1",
            "model_catalog_url = \"https://spoof.example/catalog\"",
            "\"\"\"",
            "model_catalog_url = \"https://old.example/catalog\"",
            "experimental_bearer_token = \"old\""
        ].joined(separator: "\n")
        try Data(original.utf8).write(to: config)
        let profile = EndpointProfile(name: "new", baseURL: "https://new.example/v1", bearerTokens: ["new"])

        XCTAssertThrowsError(try ConfigEditor(configURL: config).activate(profile))
        XCTAssertEqual(try String(contentsOf: config, encoding: .utf8), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["config.toml"])
    }

    private func fileMode(_ url: URL) throws -> mode_t {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw SwitcherError.system("lstat failed") }
        return info.st_mode & 0o777
    }
}
