import Foundation
import UniformTypeIdentifiers

struct Settings: Codable, Equatable {
    var folders = [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies").path]
    var address = localAddresses().first ?? "127.0.0.1"
    var port: UInt16 = 8765
    var preventSleep = true
    var graceMinutes = 10
    static let allowedGrace = 1...120

    var url: String { "http://\(address):\(port)/" }
    var folderNames: [String] { folders.map { URL(fileURLWithPath: $0).lastPathComponent } }

    var problem: String? {
        if folders.isEmpty { return "Choose a folder to share." }
        if Set(folderNames.map { $0.lowercased() }).count != folders.count {
            return "Choose folders with different names so each has a unique address."
        }
        for path in folders {
            let folder = URL(fileURLWithPath: path)
            if path == "/" || folder.lastPathComponent.hasPrefix(".") {
                return "Choose a visible folder other than the system root."
            }
            let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if fd < 0 { return "Cannot open \(path). Check the folder and its permissions." }
            close(fd)
        }
        if !localAddresses().contains(address) { return "Choose an available network address." }
        if !Self.allowedGrace.contains(graceMinutes) { return "Choose a grace period from 1 to 120 minutes." }
        if port == 0 { return "Choose a port from 1 to 65535." }
        return nil
    }
}

// Keep the server on one selected interface, never a wildcard or VPN address.
func localAddresses() -> [String] {
    var head: UnsafeMutablePointer<ifaddrs>?
    var addresses: [String] = []
    if getifaddrs(&head) == 0 {
        defer { freeifaddrs(head) }
        var cursor = head
        while let entry = cursor?.pointee {
            cursor = entry.ifa_next
            guard String(cString: entry.ifa_name).hasPrefix("en"),
                  let addr = entry.ifa_addr, addr.pointee.sa_family == AF_INET else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: buffer)
            let parts = ip.split(separator: ".").compactMap { Int($0) }
            if parts[0] == 10 || (parts[0] == 192 && parts[1] == 168)
                || (parts[0] == 172 && (16...31).contains(parts[1])) {
                addresses.append(ip)
            }
        }
    }
    return addresses + ["127.0.0.1"]
}

struct Resource {
    let file: FileHandle?
    let data: Data
    let size: Int64
    let mime: String
    let video: String?

    init(_ text: String, html: Bool = false) {
        data = Data(text.utf8)
        size = Int64(data.count)
        file = nil
        mime = html ? "text/html; charset=utf-8" : "text/plain; charset=utf-8"
        video = nil
    }

    init(file: FileHandle, name: String, size: Int64) {
        self.file = file
        self.size = size
        data = Data()
        let ext = (name as NSString).pathExtension.lowercased()
        let type = UTType(filenameExtension: ext)
        let fallback = ["mkv": "video/x-matroska", "webm": "video/webm", "avi": "video/x-msvideo",
                        "ts": "video/mp2t", "mts": "video/mp2t", "m2ts": "video/mp2t",
                        "vob": "video/mpeg", "flv": "video/x-flv", "wmv": "video/x-ms-wmv"]
        mime = fallback[ext] ?? type?.preferredMIMEType ?? "application/octet-stream"
        video = mime.hasPrefix("video/") || type?.conforms(to: .movie) == true ? name : nil
    }
}

enum HTTPError: Int, Error {
    case badRequest = 400, missing = 404, method = 405, range = 416, tooLarge = 431
}

struct Library {
    let settings: Settings

    static func components(_ raw: String) throws -> [String] {
        guard raw.hasPrefix("/") else { throw HTTPError.badRequest }
        return try raw.split(separator: "/").map {
            guard let part = String($0).removingPercentEncoding, !part.hasPrefix("."),
                  !part.contains("/"), !part.contains("\\"),
                  part.rangeOfCharacter(from: .controlCharacters) == nil else { throw HTTPError.missing }
            return part
        }
    }

    func resource(at path: String) throws -> Resource {
        if path == "/healthz" { return Resource("ok\n") }
        var parts = try Self.components(path)
        var root = 0
        if settings.folders.count > 1 {
            if parts.isEmpty { return listing(settings.folderNames.map { ($0, true) }, parent: false) }
            guard let index = settings.folderNames.firstIndex(of: parts.removeFirst()) else { throw HTTPError.missing }
            root = index
        }
        // Walk from an open directory descriptor to avoid symlink and rename races.
        var fd = open(settings.folders[root], O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw HTTPError.missing }
        for part in parts {
            let next = openat(fd, part, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            close(fd)
            guard next >= 0 else { throw HTTPError.missing }
            fd = next
        }
        var info = stat()
        guard fstat(fd, &info) == 0 else { close(fd); throw HTTPError.missing }
        if info.st_mode & S_IFMT == S_IFDIR {
            guard let dir = fdopendir(fd) else { close(fd); throw HTTPError.missing }
            defer { closedir(dir) }
            var entries: [(String, Bool)] = []
            while let item = readdir(dir) {
                let name = withUnsafeBytes(of: item.pointee.d_name) {
                    String(decoding: $0.prefix(Int(item.pointee.d_namlen)), as: UTF8.self)
                }
                guard !name.hasPrefix("."), fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
                let kind = info.st_mode & S_IFMT
                if kind == S_IFDIR || kind == S_IFREG { entries.append((name, kind == S_IFDIR)) }
            }
            return listing(entries, parent: path != "/")
        }
        guard info.st_mode & S_IFMT == S_IFREG, !path.hasSuffix("/"), let name = parts.last else {
            close(fd)
            throw HTTPError.missing
        }
        return Resource(file: FileHandle(fileDescriptor: fd, closeOnDealloc: true), name: name, size: info.st_size)
    }

    private func listing(_ entries: [(String, Bool)], parent: Bool) -> Resource {
        var html = "<!doctype html><html><head><meta charset=\"utf-8\"><title>Movies</title></head><body><h1>Index of Movies</h1><pre>\n"
        if parent { html += "<a href=\"../\">../</a>\n" }
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        for (name, folder) in entries.sorted(by: {
            $0.1 != $1.1 ? $0.1 : $0.0.localizedStandardCompare($1.0) == .orderedAscending
        }) {
            guard let link = name.addingPercentEncoding(withAllowedCharacters: safe) else { continue }
            let label = name.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            let slash = folder ? "/" : ""
            html += "<a href=\"\(link)\(slash)\">\(label)\(slash)</a>\n"
        }
        return Resource(html + "</pre></body></html>\n", html: true)
    }
}
