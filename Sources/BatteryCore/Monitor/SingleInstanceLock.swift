import Darwin
import Foundation

/// Kernel-enforced exclusive file lock (`flock`) that guarantees only one live instance
/// of the menu bar app runs per user, regardless of bundle path, `open -n`, or `swift run`.
///
/// The kernel automatically releases the lock if the owning process exits or crashes,
/// preventing stale lock files. `O_CLOEXEC` ensures spawned subprocesses (`system_profiler`,
/// `syslog`) never inherit the locked descriptor.
public final class SingleInstanceLock: @unchecked Sendable {
    public enum AcquisitionResult: Sendable {
        case acquired(SingleInstanceLock)
        /// Another live process already holds the lock; `holderPID` is its PID if readable.
        case alreadyRunning(holderPID: pid_t?)
        /// Lock file could not be opened due to a filesystem error (caller may fall back).
        case unavailable(errno: Int32)
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("BatteryStatus", isDirectory: true)
            .appendingPathComponent("instance.lock")
    }

    public let url: URL
    private var fd: Int32

    private init(url: URL, fd: Int32) {
        self.url = url
        self.fd = fd
    }

    deinit {
        release()
    }

    /// Explicitly closes the descriptor and releases the kernel lock.
    public func release() {
        if fd >= 0 {
            _ = flock(fd, LOCK_UN)
            close(fd)
            fd = -1
        }
    }

    /// Atomically tries to acquire an exclusive non-blocking lock at `url`.
    public static func tryAcquire(at url: URL = defaultURL) -> AcquisitionResult {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        let fd = url.path.withCString { path in
            Darwin.open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        }
        guard fd >= 0 else { return .unavailable(errno: errno) }

        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            // Write our PID for diagnostics and cross-process activation.
            let pidLine = "\(getpid())\n"
            _ = ftruncate(fd, 0)
            _ = lseek(fd, 0, SEEK_SET)
            _ = pidLine.utf8CString.withUnsafeBufferPointer { buf in
                // Exclude trailing NUL byte.
                Darwin.write(fd, buf.baseAddress, max(0, buf.count - 1))
            }
            return .acquired(SingleInstanceLock(url: url, fd: fd))
        }

        let err = errno
        var holderPID: pid_t?
        if err == EWOULDBLOCK || err == EAGAIN {
            var buf = [UInt8](repeating: 0, count: 32)
            let n = pread(fd, &buf, buf.count - 1, 0)
            if n > 0 {
                let text = String(decoding: buf.prefix(Int(n)), as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let parsed = pid_t(text), parsed > 0 {
                    holderPID = parsed
                }
            }
            close(fd)
            return .alreadyRunning(holderPID: holderPID)
        }

        close(fd)
        return .unavailable(errno: err)
    }
}
