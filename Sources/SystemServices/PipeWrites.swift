import Darwin
import Foundation

extension Pipe {
    /// Makes writing to this pipe throw once the process reading it is gone. By default the
    /// system sends SIGPIPE instead, which quits OpenDock before any error can be caught.
    func failWritesAfterReaderCloses() {
        _ = fcntl(fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
    }
}
