import Foundation
import Darwin

public enum Bridge {
    public static let name = "com.sadrzadehsina.tidyline"
    public static let origin = "chrome-extension://codcfeanegojdafcnlkhfbpgbmfndfbb/"
    public static let unavailable = Data(#"{"error":"Open Tidyline and choose Connect Chrome in Settings."}"#.utf8)
    public static let limit = 8 * 1024 * 1024

    public enum Failure: Error { case invalid, unavailable }

    public static func read(_ fd: Int32) throws -> Data {
        func exactly(_ count: Int) throws -> Data {
            var data = Data(count: count)
            try data.withUnsafeMutableBytes { bytes in
                var offset = 0
                while offset < count {
                    let n = Darwin.read(fd, bytes.baseAddress! + offset, count - offset)
                    if n < 0 && errno == EINTR { continue }
                    guard n > 0 else { throw Failure.invalid }
                    offset += n
                }
            }
            return data
        }
        let length = try exactly(4).withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }
        guard length > 0, length <= limit else { throw Failure.invalid }
        return try exactly(length)
    }

    public static func write(_ data: Data, to fd: Int32) throws {
        guard !data.isEmpty, data.count <= limit else { throw Failure.invalid }
        var count = UInt32(data.count)
        var frame = Data(bytes: &count, count: 4)
        frame.append(data)
        try frame.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let n = Darwin.write(fd, bytes.baseAddress! + offset, bytes.count - offset)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw Failure.invalid }
                offset += n
            }
        }
    }

    static var path: String { FileManager.default.temporaryDirectory.appending(path: "tidyline-\(getuid())/chrome").path }

    private static func openSocket(listener: Bool) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        address.sun_len = UInt8(size)
        let path = path
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { throw Failure.invalid }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Failure.unavailable }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                listener ? bind(fd, $0, size) : connect(fd, $0, size)
            }
        }
        guard status == 0 else { close(fd); throw Failure.unavailable }
        return fd
    }

    private static func prepare(_ fd: Int32) throws {
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { throw Failure.invalid }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var flag: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &flag, socklen_t(MemoryLayout.size(ofValue: flag)))
        var timeout = timeval(tv_sec: 20, tv_usec: 0)
        for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
            setsockopt(fd, SOL_SOCKET, option, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
        }
    }

    public static func forward(_ data: Data) throws -> Data {
        let fd = try openSocket(listener: false)
        defer { close(fd) }
        try prepare(fd)
        try write(data, to: fd)
        return try read(fd)
    }

    public static func listenForChrome(handle: @escaping @Sendable (Data) async -> Data) throws {
        let directory = (path as NSString).deletingLastPathComponent
        guard mkdir(directory, 0o700) == 0 || errno == EEXIST else { throw Failure.unavailable }
        var info = stat()
        guard lstat(directory, &info) == 0, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else { throw Failure.invalid }
        if let existing = try? openSocket(listener: false) {
            close(existing)
            throw Failure.unavailable
        }
        unlink(path)
        let fd = try openSocket(listener: true)
        guard listen(fd, 8) == 0 else { close(fd); throw Failure.unavailable }
        DispatchQueue.global(qos: .userInitiated).async {
            defer { close(fd) }
            while true {
                let client = accept(fd, nil, nil)
                if client < 0 && errno == EINTR { continue }
                guard client >= 0 else { return }
                DispatchQueue.global().async {
                    do {
                        try prepare(client)
                        let data = try read(client)
                        Task {
                            let reply = await handle(data)
                            DispatchQueue.global().async {
                                defer { close(client) }
                                try? write(reply, to: client)
                            }
                        }
                    } catch { close(client) }
                }
            }
        }
    }
}
