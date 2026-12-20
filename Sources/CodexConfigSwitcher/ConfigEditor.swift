import Foundation
import Darwin

enum SwitcherError: LocalizedError {
    case validation(String)
    case system(String)
    var errorDescription: String? {
        switch self { case .validation(let m), .system(let m): return m }
    }
}

struct ConfigEditor {
    let configURL: URL
    private static let retainedBackupCount = 1

    init() throws {
        let env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let custom = env["CODEX_HOME"], !custom.isEmpty {
            let path = (custom as NSString).expandingTildeInPath
            configURL = URL(fileURLWithPath: path, relativeTo: home).standardizedFileURL.appendingPathComponent("config.toml")
        } else {
            configURL = home.appendingPathComponent(".codex/config.toml")
        }
    }

    init(configURL: URL) {
        self.configURL = configURL
    }

    init(configPath: String) throws {
        let path = configPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { throw SwitcherError.validation("config.toml 路径不能为空。") }
        let expanded = (path as NSString).expandingTildeInPath
        configURL = URL(fileURLWithPath: expanded, relativeTo: FileManager.default.homeDirectoryForCurrentUser).standardizedFileURL
    }

    func activeProviderID() throws -> String {
        let data = try readConfig()
        guard let text = String(data: data, encoding: .utf8) else { throw SwitcherError.validation("config.toml 不是有效的 UTF-8 文本。") }
        return try Self.inspect(text).providerID
    }

    @discardableResult
    func activate(_ profile: EndpointProfile) throws -> URL {
        try validate(profile)
        try ProfileStore.rejectSymlinkOrNonFile(configURL)
        let before = try Data(contentsOf: configURL)
        let mode = try Self.permissions(configURL.path)
        guard let source = String(data: before, encoding: .utf8) else { throw SwitcherError.validation("config.toml 不是有效的 UTF-8 文本。") }
        let edited = try Self.replacingThreeValues(in: source, profile: profile)
        guard let output = edited.data(using: .utf8) else { throw SwitcherError.validation("无法编码更新后的配置。") }

        let backup = configURL.deletingLastPathComponent().appendingPathComponent("config.toml.backup-\(Self.timestamp())")
        try Self.writeNewFile(before, to: backup, mode: 0o600)
        try Self.atomicReplace(output, at: configURL, expected: before, mode: mode)
        Self.pruneBackups(in: configURL.deletingLastPathComponent())
        return backup
    }

    private static func pruneBackups(in directory: URL) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }
        let backups = files
            .filter { $0.lastPathComponent.hasPrefix("config.toml.backup-") }
            .filter { (try? permissions($0.path)) != nil }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in backups.dropFirst(retainedBackupCount) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func readConfig() throws -> Data {
        try ProfileStore.rejectSymlinkOrNonFile(configURL)
        return try Data(contentsOf: configURL)
    }

    private func validate(_ profile: EndpointProfile) throws {
        guard !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SwitcherError.validation("先给这组配置起个名字。") }
        for (key, text) in [("base_url", profile.baseURL), ("model_catalog_url", profile.modelCatalogURL)] {
            guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
                throw SwitcherError.validation("\(key) 必须是有效的 http 或 https 地址。")
            }
        }
        guard !profile.selectedBearerToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SwitcherError.validation("先填写并选择一个 experimental_bearer_token。")
        }
        guard !profile.baseURL.contains("\n"), !profile.modelCatalogURL.contains("\n"), !profile.selectedBearerToken.contains("\n") else {
            throw SwitcherError.validation("三个配置值必须是单行文本。")
        }
    }

    private struct Inspection { let providerID: String }
    private struct Assignment { let key: String; let valueRange: NSRange }

    private static func replacingThreeValues(in source: String, profile: EndpointProfile) throws -> String {
        let providerID = try inspect(source).providerID
        let wantedSection = ["model_providers", providerID]
        var lines = source.components(separatedBy: "\n")
        var section: [String] = []
        var matchingSections = 0
        var occurrences: [String: [(Int, Assignment)]] = [:]
        var multiline: Character?
        for (index, line) in lines.enumerated() {
            if multiline == nil {
                if let header = try tableHeader(line) {
                    section = header
                    if header == wantedSection { matchingSections += 1 }
                } else if section == wantedSection, let item = try assignment(in: line), ["base_url", "model_catalog_url", "experimental_bearer_token"].contains(item.key) {
                    occurrences[item.key, default: []].append((index, item))
                }
            }
            advanceMultilineState(line, state: &multiline)
        }
        guard matchingSections == 1 else { throw SwitcherError.validation("活动提供商配置节必须恰好出现一次；已停止修改。") }
        let values = [
            ("base_url", profile.baseURL),
            ("model_catalog_url", profile.modelCatalogURL),
            ("experimental_bearer_token", profile.selectedBearerToken)
        ]
        for (key, _) in values {
            guard let items = occurrences[key], items.count == 1 else { throw SwitcherError.validation("活动提供商节中的 \(key) 必须恰好出现一次；已停止修改。") }
            let (index, item) = items[0]
            _ = try parseTOMLString(lines[index], range: item.valueRange)
        }
        for (key, value) in values {
            let (index, item) = occurrences[key]![0]
            lines[index] = (lines[index] as NSString).replacingCharacters(in: item.valueRange, with: tomlString(value))
        }
        let result = lines.joined(separator: "\n")
        try verifyTargetValues(result, providerID: providerID, expected: Dictionary(uniqueKeysWithValues: values))
        return result
    }

    private static func inspect(_ source: String) throws -> Inspection {
        var insideTable = false
        var providers: [String] = []
        var multiline: Character?
        for line in source.components(separatedBy: "\n") {
            if multiline == nil {
                if try tableHeader(line) != nil { insideTable = true }
                else if !insideTable, let item = try assignment(in: line), item.key == "model_provider" {
                    providers.append(try parseTOMLString(line, range: item.valueRange))
                }
            }
            advanceMultilineState(line, state: &multiline)
        }
        guard providers.count == 1, let id = providers.first, !id.isEmpty else {
            throw SwitcherError.validation("config.toml 中必须有且仅有一个顶层 model_provider 字符串。")
        }
        return Inspection(providerID: id)
    }

    private static func verifyTargetValues(_ source: String, providerID: String, expected: [String: String]) throws {
        var section: [String] = []
        var found: [String: String] = [:]
        var multiline: Character?
        for line in source.components(separatedBy: "\n") {
            if multiline == nil {
                if let header = try tableHeader(line) { section = header }
                else if section == ["model_providers", providerID], let item = try assignment(in: line), expected[item.key] != nil {
                    found[item.key] = try parseTOMLString(line, range: item.valueRange)
                }
            }
            advanceMultilineState(line, state: &multiline)
        }
        for (key, value) in expected where found[key] != value { throw SwitcherError.validation("更新后的 \(key) 未能正确校验；已停止写入。") }
    }

    private static func tableHeader(_ line: String) throws -> [String]? {
        let visible = stripComment(line).trimmingCharacters(in: .whitespacesAndNewlines)
        guard visible.hasPrefix("[") else { return nil }
        if visible.hasPrefix("[[") { return [] }
        guard visible.hasSuffix("]") else { throw SwitcherError.validation("遇到无法识别的 TOML 表头；已停止切换。") }
        return try parseDottedKeys(String(visible.dropFirst().dropLast()))
    }

    private static func advanceMultilineState(_ line: String, state: inout Character?) {
        enum Mode: Equatable { case normal, basic, literal, multilineBasic, multilineLiteral }
        var mode: Mode
        if state == "\"" { mode = .multilineBasic }
        else if state == "'" { mode = .multilineLiteral }
        else { mode = .normal }
        let chars = Array(line)
        var i = 0
        var escaped = false
        while i < chars.count {
            switch mode {
            case .normal:
                if chars[i] == "#" { i = chars.count; continue }
                if chars[i] == "\"" {
                    if i + 2 < chars.count, chars[i + 1] == "\"", chars[i + 2] == "\"" {
                        mode = .multilineBasic; state = "\""; i += 3; escaped = false; continue
                    }
                    mode = .basic; i += 1; escaped = false; continue
                }
                if chars[i] == "'" {
                    if i + 2 < chars.count, chars[i + 1] == "'", chars[i + 2] == "'" {
                        mode = .multilineLiteral; state = "'"; i += 3; continue
                    }
                    mode = .literal; i += 1; continue
                }
                i += 1
            case .basic:
                if chars[i] == "\\" && !escaped { escaped = true; i += 1; continue }
                if chars[i] == "\"" && !escaped { mode = .normal }
                escaped = false; i += 1
            case .literal:
                if chars[i] == "'" { mode = .normal }
                i += 1
            case .multilineBasic:
                if chars[i] == "\\" && !escaped { escaped = true; i += 1; continue }
                if !escaped, i + 2 < chars.count, chars[i] == "\"", chars[i + 1] == "\"", chars[i + 2] == "\"" {
                    mode = .normal; state = nil; i += 3; escaped = false; continue
                }
                escaped = false; i += 1
            case .multilineLiteral:
                if i + 2 < chars.count, chars[i] == "'", chars[i + 1] == "'", chars[i + 2] == "'" {
                    mode = .normal; state = nil; i += 3; continue
                }
                i += 1
            }
        }
        if mode == .multilineBasic { state = "\"" }
        else if mode == .multilineLiteral { state = "'" }
        else { state = nil }
    }

    private static func parseDottedKeys(_ text: String) throws -> [String] {
        let chars = Array(text)
        var i = 0
        var result: [String] = []
        func skipSpace() { while i < chars.count && (chars[i] == " " || chars[i] == "\t") { i += 1 } }
        while i < chars.count {
            skipSpace()
            guard i < chars.count else { break }
            let key: String
            if chars[i] == "\"" || chars[i] == "'" {
                let quote = chars[i]
                let start = i
                i += 1
                var escaped = false
                var closed = false
                while i < chars.count {
                    let c = chars[i]
                    i += 1
                    if quote == "\"" && c == "\\" && !escaped { escaped = true; continue }
                    if c == quote && !escaped { closed = true; break }
                    escaped = false
                }
                guard closed else { throw SwitcherError.validation("TOML 表名引号未闭合。") }
                let token = String(chars[start..<i])
                key = try parseTOMLString(token, range: NSRange(location: 0, length: (token as NSString).length))
            } else {
                let start = i
                while i < chars.count && chars[i] != "." { i += 1 }
                let token = String(chars[start..<i]).trimmingCharacters(in: .whitespaces)
                guard token.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil else { throw SwitcherError.validation("遇到无法安全识别的 TOML 表名。") }
                key = token
            }
            result.append(key)
            skipSpace()
            if i == chars.count { break }
            guard chars[i] == "." else { throw SwitcherError.validation("TOML 表名格式无效。") }
            i += 1
            guard i < chars.count else { throw SwitcherError.validation("TOML 表名不能以点结尾。") }
        }
        guard !result.isEmpty else { throw SwitcherError.validation("TOML 表名为空。") }
        return result
    }

    private static func stripComment(_ line: String) -> String {
        let ns = line as NSString
        var basic = false, literal = false, escaped = false
        for i in 0..<ns.length {
            let c = ns.character(at: i)
            if c == 0x23 && !basic && !literal { return ns.substring(to: i) }
            if basic {
                if c == 0x5C && !escaped { escaped = true; continue }
                if c == 0x22 && !escaped { basic = false }
                escaped = false
            } else if literal { if c == 0x27 { literal = false } }
            else if c == 0x22 { basic = true }
            else if c == 0x27 { literal = true }
        }
        return line
    }

    private static func assignment(in line: String) throws -> Assignment? {
        let ns = line as NSString
        var equals: Int?
        var basic = false, literal = false, escaped = false
        for i in 0..<ns.length {
            let c = ns.character(at: i)
            if c == 0x23 && !basic && !literal { break }
            if basic {
                if c == 0x5C && !escaped { escaped = true; continue }
                if c == 0x22 && !escaped { basic = false }
                escaped = false
            } else if literal { if c == 0x27 { literal = false } }
            else if c == 0x22 { basic = true }
            else if c == 0x27 { literal = true }
            else if c == 0x3D { equals = i; break }
        }
        guard let eq = equals else { return nil }
        let key = ns.substring(to: eq).trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil else { return nil }
        let comment = stripComment(line) as NSString
        var start = eq + 1
        while start < comment.length && isSpace(comment.character(at: start)) { start += 1 }
        var end = comment.length
        while end > start && isSpace(comment.character(at: end - 1)) { end -= 1 }
        guard start < end else { return nil }
        return Assignment(key: key, valueRange: NSRange(location: start, length: end - start))
    }

    private static func parseTOMLString(_ text: String, range: NSRange) throws -> String {
        let ns = text as NSString
        let raw = ns.substring(with: range)
        guard !raw.hasPrefix("\"\"\"") && !raw.hasPrefix("'''"), raw.count >= 2,
              let quote = raw.first, raw.last == quote, quote == "\"" || quote == "'" else {
            throw SwitcherError.validation("相关配置值必须是单行 TOML 字符串。")
        }
        let body = String(raw.dropFirst().dropLast())
        if quote == "'" { return body }
        var output = ""
        var iterator = body.makeIterator()
        while let c = iterator.next() {
            guard c == "\\" else { output.append(c); continue }
            guard let next = iterator.next() else { throw SwitcherError.validation("TOML 字符串转义无效。") }
            switch next {
            case "\\": output.append("\\")
            case "\"": output.append("\"")
            case "n": output.append("\n")
            case "r": output.append("\r")
            case "t": output.append("\t")
            case "b": output.append("\u{8}")
            case "f": output.append("\u{c}")
            default: throw SwitcherError.validation("相关 TOML 字符串包含暂不支持的转义；已停止修改。")
            }
        }
        return output
    }

    private static func tomlString(_ value: String) -> String {
        var result = "\""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: result += "\\\""
            case 0x5C: result += "\\\\"
            case 0x08: result += "\\b"
            case 0x09: result += "\\t"
            case 0x0A: result += "\\n"
            case 0x0C: result += "\\f"
            case 0x0D: result += "\\r"
            case 0..<0x20, 0x7F: result += String(format: "\\u%04X", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }

    private static func isSpace(_ c: unichar) -> Bool { c == 0x20 || c == 0x09 || c == 0x0D }

    private static func permissions(_ path: String) throws -> mode_t {
        var info = stat()
        guard lstat(path, &info) == 0 else { throw SwitcherError.system("无法读取配置文件权限。") }
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw SwitcherError.validation("config.toml 必须是普通文件。") }
        return info.st_mode & 0o777
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date()) + "-" + String(UUID().uuidString.prefix(8))
    }

    private static func writeNewFile(_ data: Data, to url: URL, mode: mode_t) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: NSNumber(value: mode)]) else {
            throw SwitcherError.system("无法创建配置备份。")
        }
        try ProfileStore.setPermissions(url.path, mode: mode)
    }

    private static func atomicReplace(_ data: Data, at destination: URL, expected: Data, mode: mode_t) throws {
        guard try Data(contentsOf: destination) == expected else { throw SwitcherError.validation("config.toml 在切换期间发生变化；没有覆盖新内容。") }
        let temp = destination.deletingLastPathComponent().appendingPathComponent(".codex-config-\(UUID().uuidString).tmp")
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL, mode)
        guard fd >= 0 else { throw SwitcherError.system("无法创建临时配置文件。") }
        defer { _ = close(fd); _ = unlink(temp.path) }
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let count = Darwin.write(fd, base.advanced(by: offset), raw.count - offset)
                guard count > 0 else { throw SwitcherError.system("写入临时配置失败。") }
                offset += count
            }
        }
        guard fchmod(fd, mode) == 0, fsync(fd) == 0 else { throw SwitcherError.system("无法保存临时配置文件。") }
        guard try Data(contentsOf: destination) == expected else { throw SwitcherError.validation("config.toml 在写入期间发生变化；没有覆盖新内容。") }
        guard rename(temp.path, destination.path) == 0 else { throw SwitcherError.system("无法原子替换 config.toml：\(String(cString: strerror(errno)))") }
        let dirFD = open(destination.deletingLastPathComponent().path, O_RDONLY)
        if dirFD >= 0 { _ = fsync(dirFD); _ = close(dirFD) }
    }
}
