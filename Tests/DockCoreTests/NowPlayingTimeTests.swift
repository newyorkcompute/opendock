import DockCore
import Foundation
import Testing

@Suite("Now Playing times")
struct NowPlayingTimeTests {
    /// A web page sets these, with `navigator.mediaSession.setPositionState`.
    @Test(arguments: [1e19, 1e300, .infinity]) func showsAnAbsurdLengthWithoutCrashing(_ seconds: Double) {
        #expect(NowPlayingFormatting.time(seconds) == "999:59:59")
        let track = NowPlayingTrack(title: "Live", duration: seconds, elapsed: 5, isPlaying: false)
        #expect(NowPlayingFormatting.remaining(for: track, at: .now) == "-999:59:59")
    }

    @Test func showsWhatIsNotATimeAsZero() {
        #expect(NowPlayingFormatting.time(.nan) == "0:00")
        #expect(NowPlayingFormatting.time(-1e300) == "0:00")
    }
}
