import Testing

@testable import SystemServices

@Suite("Now Playing helper environment")
struct HelperEnvironmentTests {
    @Test func dropsVariablesThatLoadOtherCode() {
        let environment = MediaRemoteHelperProvider.environment(from: [
            "PERL5OPT": "-Mevil", "PERL5LIB": "/tmp", "PERL5DB": "x", "DYLD_INSERT_LIBRARIES": "/tmp/evil.dylib",
            "HOME": "/Users/a", "TMPDIR": "/tmp/a",
        ])
        #expect(environment == ["HOME": "/Users/a", "TMPDIR": "/tmp/a"])
    }
}
