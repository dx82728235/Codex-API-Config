import Foundation
import Darwin

struct EndpointProfile: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var baseURL: String
    var bearerTokens: [String]
    var selectedTokenIndex: Int

    var modelCatalogURL: String {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        return base + "/models"
    }

    var selectedBearerToken: String {
        guard bearerTokens.indices.contains(selectedTokenIndex) else { return "" }
        return bearerTokens[selectedTokenIndex]
    }

    init(id: UUID = UUID(), name: String, baseURL: String, bearerTokens: [String] = [""], selectedTokenIndex: Int = 0) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.bearerTokens = bearerTokens.isEmpty ? [""] : bearerTokens
        self.selectedTokenIndex = min(max(selectedTokenIndex, 0), self.bearerTokens.count - 1)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, baseURL, modelCatalogURL, bearerToken, bearerTokens, selectedTokenIndex
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try values.decode(String.self, forKey: .name)
        baseURL = try values.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        if let decodedTokens = try values.decodeIfPresent([String].self, forKey: .bearerTokens) {
            bearerTokens = decodedTokens
        } else {
            bearerTokens = [try values.decodeIfPresent(String.self, forKey: .bearerToken) ?? ""]
        }
        if bearerTokens.isEmpty { bearerTokens = [""] }
        let selected = try values.decodeIfPresent(Int.self, forKey: .selectedTokenIndex) ?? 0
        selectedTokenIndex = min(max(selected, 0), bearerTokens.count - 1)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(baseURL, forKey: .baseURL)
        try values.encode(modelCatalogURL, forKey: .modelCatalogURL)
        try values.encode(bearerTokens, forKey: .bearerTokens)
        try values.encode(selectedTokenIndex, forKey: .selectedTokenIndex)
        // Keep compatibility with profile files created by the previous single-token build.
        try values.encode(selectedBearerToken, forKey: .bearerToken)
    }
}

struct ProfileStore {
    let directoryURL: URL
    private var fileURL: URL { directoryURL.appendingPathComponent("profiles.json") }

    init() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        directoryURL = home.appendingPathComponent(".codex-config-switcher", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        var info = stat()
        guard lstat(directoryURL.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else {
            throw SwitcherError.validation("配置档目录必须是本机普通目录，不能是符号链接。")
        }
        try Self.setPermissions(directoryURL.path, mode: 0o700)
    }

    func load() throws -> [EndpointProfile] {
        var info = stat()
        if lstat(fileURL.path, &info) != 0 {
            if errno == ENOENT { return [] }
            throw SwitcherError.system("无法检查配置档文件：\(String(cString: strerror(errno)))")
        }
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw SwitcherError.validation("配置档必须是普通文件，不能是符号链接。") }
        let profiles = try JSONDecoder().decode([EndpointProfile].self, from: Data(contentsOf: fileURL))
        try Self.setPermissions(fileURL.path, mode: 0o600)
        return profiles
    }

    func save(_ profiles: [EndpointProfile]) throws {
        var info = stat()
        if lstat(fileURL.path, &info) == 0 {
            guard (info.st_mode & S_IFMT) == S_IFREG else { throw SwitcherError.validation("配置档必须是普通文件，不能是符号链接。") }
        } else if errno != ENOENT {
            throw SwitcherError.system("无法检查配置档文件：\(String(cString: strerror(errno)))")
        }
        let data = try JSONEncoder.prettyEncoder.encode(profiles)
        try data.write(to: fileURL, options: .atomic)
        try Self.setPermissions(fileURL.path, mode: 0o600)
    }

    static func setPermissions(_ path: String, mode: mode_t) throws {
        guard chmod(path, mode) == 0 else {
            throw SwitcherError.system("无法设置本地文件权限：\(String(cString: strerror(errno)))")
        }
    }

    static func rejectSymlinkOrNonFile(_ url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            throw SwitcherError.system("无法检查文件：\(String(cString: strerror(errno)))")
        }
        guard (info.st_mode & S_IFMT) == S_IFREG else {
            throw SwitcherError.validation("拒绝读取符号链接或非普通文件：\(url.path)")
        }
    }
}

private extension JSONEncoder {
    static var prettyEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
