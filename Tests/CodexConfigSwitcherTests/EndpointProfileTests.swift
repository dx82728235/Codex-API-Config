import XCTest
@testable import CodexConfigSwitcher

final class EndpointProfileTests: XCTestCase {
    func testModelCatalogURLIsDerivedFromBaseURL() {
        let profile = EndpointProfile(name: "test", baseURL: " https://api.example.com/v1/  ")
        XCTAssertEqual(profile.modelCatalogURL, "https://api.example.com/v1/models")
    }

    func testLegacySingleTokenProfileMigrates() throws {
        let data = Data(#"{"name":"legacy","baseURL":"https://api.example.com/v1","modelCatalogURL":"https://ignored.example/models","bearerToken":"old-secret"}"#.utf8)
        let profile = try JSONDecoder().decode(EndpointProfile.self, from: data)
        XCTAssertEqual(profile.bearerTokens, ["old-secret"])
        XCTAssertEqual(profile.selectedBearerToken, "old-secret")
        XCTAssertEqual(profile.modelCatalogURL, "https://api.example.com/v1/models")
    }

    func testMultipleTokensAndSelectedIndexRoundTrip() throws {
        let data = Data(#"{"name":"multi","baseURL":"https://api.example.com/v1","bearerTokens":["first","second"],"selectedTokenIndex":1}"#.utf8)
        let profile = try JSONDecoder().decode(EndpointProfile.self, from: data)
        let encoded = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(EndpointProfile.self, from: encoded)
        XCTAssertEqual(decoded.bearerTokens, ["first", "second"])
        XCTAssertEqual(decoded.selectedTokenIndex, 1)
        XCTAssertEqual(decoded.selectedBearerToken, "second")
    }
}
