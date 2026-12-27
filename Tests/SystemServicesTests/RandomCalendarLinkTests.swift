import Foundation
import RandomInputs
import Testing

@testable import SystemServices

/// Invitations with anything in them. The Join button opens a video call's web page or isn't
/// there.
@MainActor
@Suite("Random calendar links")
struct RandomCalendarLinkTests {
    private let hosts = ["zoom.us", "zoomgov.com", "meet.google.com", "teams.microsoft.com", "webex.com"]

    @Test func aLinkIsAVideoCallsWebPageOrNothing() async throws {
        var found = 0
        let seeds = RandomInputs.seeds(300)
        for seed in seeds {
            var random = RandomInputs(seed: seed)
            let url = random.chance(0.5) ? URL(string: link(&random)) : nil
            let location = random.chance(0.5) ? link(&random) : nil
            let notes = random.list(upTo: 4) { random in random.text() + " " + link(&random) }.joined(separator: "\n")
            if let link = CalendarService.conferenceURL(url: url, location: location, notes: notes) {
                found += 1
                #expect(["http", "https"].contains(link.scheme?.lowercased()), "seed \(seed): \(link)")
                let server = try #require(serverName(in: link.absoluteString), "seed \(seed): \(link)")
                #expect(
                    CalendarService.conferenceHosts.contains { server == $0 || server.hasSuffix("." + $0) },
                    "seed \(seed): \(link)")
            }
            // Lets the main actor's other tests in between.
            await Task.yield()
        }
        #expect(found > seeds.count / 10, "too few links are found for this to test much")
    }

    /// The server a browser would go to, worked out without `URL`.
    private func serverName(in link: String) -> String? {
        guard let start = link.range(of: "://")?.upperBound else { return nil }
        let authority = link[start...].prefix { !"/?#\\".contains($0) }
        let server = authority.split(separator: "@", omittingEmptySubsequences: false).last ?? ""
        return server.prefix { $0 != ":" }.lowercased()
    }

    private func link(_ random: inout RandomInputs) -> String {
        let scheme = random.pick(["https://", "https://", "HTTP://", "file://", "smb://", "javascript:", ""])
        let before = random.pick([
            "", "", "us02web.", "evil.example/", "evil.example\\@", "evil.example#", "user@", "a%2F.",
        ])
        let after = random.pick([
            "", "", "/j/1", ":8443/j", ".evil.example/", "@evil.example", "\\@evil.example", "?a=b",
        ])
        return scheme + before + random.pick(hosts) + after + (random.chance(0.3) ? random.text() : "")
    }
}
