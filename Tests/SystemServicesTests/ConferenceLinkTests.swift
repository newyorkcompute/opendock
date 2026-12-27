import Foundation
import Testing

@testable import SystemServices

@MainActor
@Suite("Calendar video-call links")
struct ConferenceLinkTests {
    private func link(url: String? = nil, location: String? = nil, notes: String? = nil) -> String? {
        CalendarService.conferenceURL(url: url.flatMap(URL.init(string:)), location: location, notes: notes)?
            .absoluteString
    }

    @Test func findsAWebLinkInAnyField() {
        #expect(link(url: "https://zoom.us/j/1") == "https://zoom.us/j/1")
        #expect(link(url: "HTTPS://us02web.zoom.us/j/1") == "HTTPS://us02web.zoom.us/j/1")
        #expect(link(location: "https://meet.google.com/abc") == "https://meet.google.com/abc")
        #expect(link(notes: "Join at https://teams.microsoft.com/l/1 on time") == "https://teams.microsoft.com/l/1")
    }

    @Test(
        arguments: [
            "file://zoom.us/System/Applications/Calculator.app", "smb://zoom.us/share", "ssh://zoom.us",
            "shortcuts://zoom.us/run-shortcut?name=x", "vnc://meet.google.com",
        ])
    func ignoresLinksThatAreNotWebPages(_ hostile: String) {
        #expect(link(url: hostile) == nil)
        #expect(link(location: hostile, notes: hostile) == nil)
        #expect(link(url: hostile, notes: "https://zoom.us/j/1") == "https://zoom.us/j/1")
    }

    @Test func ignoresOtherHosts() {
        #expect(link(url: "https://zoom.us.evil.example/j/1") == nil)
        #expect(link(url: "https://notzoom.us/j/1") == nil)
    }
}
