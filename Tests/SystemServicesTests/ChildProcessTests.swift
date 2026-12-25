import Foundation
import Testing

@testable import SystemServices

/// Talking to child processes that are slow to answer, or gone.
@MainActor
@Suite("Child processes")
struct ChildProcessTests {
    /// Without the guard this doesn't fail: SIGPIPE ends the whole test run.
    @Test func writingToAProcessThatIsGoneThrows() throws {
        let pipe = Pipe()
        pipe.failWritesAfterReaderCloses()
        try pipe.fileHandleForReading.close()
        #expect(throws: (any Error).self) {
            try pipe.fileHandleForWriting.write(contentsOf: Data("toggle\n".utf8))
        }
    }

    @Test func aScriptIsStoppedOnlyAfterItsTimeout() async {
        let slow = "delay 1\nreturn 7"
        #expect(await OSAScriptRunner(timeout: 0.2).run(slow) == nil)
        #expect(await OSAScriptRunner(timeout: 60).run(slow) == "7\n")
    }
}
