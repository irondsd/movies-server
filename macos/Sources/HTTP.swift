import Foundation
import Network

struct Request {
    let head: Bool
    let path: String
    let range: String?

    init(_ header: Data) throws {
        guard let text = String(data: header, encoding: .utf8) else { throw HTTPError.badRequest }
        let lines = text.components(separatedBy: "\r\n")
        let fields = lines[0].split(separator: " ")
        guard fields.count == 3, ["HTTP/1.0", "HTTP/1.1"].contains(fields[2]) else { throw HTTPError.badRequest }
        guard fields[0] == "GET" || fields[0] == "HEAD" else { throw HTTPError.method }
        head = fields[0] == "HEAD"
        path = String(fields[1].prefix { $0 != "?" })
        var bytes: String?
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            if pair.count == 2, pair[0].lowercased() == "range" {
                guard bytes == nil else { throw HTTPError.badRequest }
                bytes = pair[1].trimmingCharacters(in: .whitespaces)
            }
        }
        range = bytes
    }

    // Multiple ranges are optional in HTTP. Fall back to a full response for them.
    func interval(size: Int64) throws -> Range<Int64>? {
        guard let range, range.lowercased().hasPrefix("bytes="), !range.contains(",") else { return nil }
        let ends = range.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard ends.count == 2, size > 0 else { throw HTTPError.range }
        if ends[0].isEmpty {
            guard let suffix = Int64(ends[1]), suffix > 0 else { throw HTTPError.range }
            return max(0, size - suffix)..<size
        }
        guard let start = Int64(ends[0]), start >= 0, start < size else { throw HTTPError.range }
        if ends[1].isEmpty { return start..<size }
        guard let last = Int64(ends[1]), last >= start else { throw HTTPError.range }
        return start..<(min(last, size - 1) + 1)
    }
}

enum ServerEvent {
    case ready, failure(String), sent(String, String, Int)
}

final class HTTPServer {
    private let queue = DispatchQueue(label: "MoviesServer.http", qos: .userInitiated)
    private let library: Library
    private let listener: NWListener
    private let event: (ServerEvent) -> Void
    private var clients: [UUID: Client] = [:]
    private var watchdog: DispatchSourceTimer?
    private var stopped = false

    init(settings: Settings, event: @escaping (ServerEvent) -> Void) throws {
        let parameters = NWParameters.tcp
        guard let port = NWEndpoint.Port(rawValue: settings.port), let ip = IPv4Address(settings.address) else {
            throw HTTPError.badRequest
        }
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(ip), port: port)
        listener = try NWListener(using: parameters)
        library = Library(settings: settings)
        self.event = event
    }

    func start() {
        listener.stateUpdateHandler = { [weak self] state in
            guard let self, !self.stopped else { return }
            switch state {
            case .ready: self.event(.ready)
            case .failed(let error), .waiting(let error):
                let message = error == .posix(.EADDRINUSE)
                    ? "Port \(self.library.settings.port) is busy. Stop the Docker server or choose another port."
                    : error.localizedDescription
                self.event(.failure(message))
                self.shutdown()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, !self.stopped, self.clients.count < 64 else { connection.cancel(); return }
            let id = UUID()
            let client = Client(connection, self.library, self.event) { [weak self] in
                self?.clients[id] = nil
            }
            self.clients[id] = client
            client.start(self.queue)
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5, repeating: 5, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            for client in self.clients.values where client.deadline < .now() { client.finish() }
        }
        watchdog = timer
        timer.resume()
        listener.start(queue: queue)
    }

    func stop() { queue.async { self.shutdown() } }

    private func shutdown() {
        stopped = true
        listener.cancel()
        watchdog?.cancel()
        for client in clients.values { client.finish() }
    }
}

// One response per connection. A completed write permits the next disk read,
// keeping memory bounded even when the player pauses or stops reading.
private final class Client {
    let connection: NWConnection
    let library: Library
    let event: (ServerEvent) -> Void
    let close: () -> Void
    let peer: String
    var deadline = DispatchTime.now() + 15
    private var header = Data()
    private var done = false

    init(_ connection: NWConnection, _ library: Library, _ event: @escaping (ServerEvent) -> Void,
         close: @escaping () -> Void) {
        self.connection = connection
        self.library = library
        self.event = event
        self.close = close
        if case let .hostPort(host, _) = connection.endpoint { peer = "\(host)" }
        else { peer = connection.endpoint.debugDescription }
    }

    func start(_ queue: DispatchQueue) {
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.finish() }
        }
        connection.start(queue: queue)
        receive()
    }

    func finish() {
        guard !done else { return }
        done = true
        connection.cancel()
        close()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, eof, error in
            guard let self, !self.done else { return }
            guard let data, !data.isEmpty, error == nil else { self.finish(); return }
            self.header.append(data)
            if self.header.count > 32_768 { self.fail(.tooLarge); return }
            if let end = self.header.range(of: Data("\r\n\r\n".utf8)) {
                do { try self.respond(Request(self.header[..<end.lowerBound])) }
                catch let error as HTTPError { self.fail(error) }
                catch { self.fail(.missing) }
            } else if eof { self.finish() }
            else { self.receive() }
        }
    }

    private func fail(_ error: HTTPError, extra: String = "") {
        let allow = error == .method ? "Allow: GET, HEAD\r\n" : ""
        send(Data("HTTP/1.1 \(error.rawValue) Error\r\n\(allow)\(extra)Content-Length: 0\r\nConnection: close\r\n\r\n".utf8))
    }

    private func respond(_ request: Request) throws {
        let resource = try library.resource(at: request.path)
        var fields = "Content-Type: \(resource.mime)\r\nX-Content-Type-Options: nosniff\r\n"
        fields += "Content-Security-Policy: default-src 'none'; media-src 'self'\r\n"
        var status = "200 OK"
        var count = resource.size
        if let file = resource.file {
            fields += "Accept-Ranges: bytes\r\n"
            do {
                if let bytes = try request.interval(size: resource.size) {
                    try file.seek(toOffset: UInt64(bytes.lowerBound))
                    count = bytes.upperBound - bytes.lowerBound
                    status = "206 Partial Content"
                    fields += "Content-Range: bytes \(bytes.lowerBound)-\(bytes.upperBound - 1)/\(resource.size)\r\n"
                }
            } catch HTTPError.range {
                fail(.range, extra: "Content-Range: bytes */\(resource.size)\r\n")
                return
            }
        } else if resource.mime.hasPrefix("text/html"), !request.path.hasSuffix("/") {
            let encoded = try Library.components(request.path).map {
                $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            }.joined(separator: "/")
            status = "301 Moved Permanently"
            fields += "Location: /\(encoded)/\r\n"
            count = 0
        }
        var response = Data("HTTP/1.1 \(status)\r\n\(fields)Content-Length: \(count)\r\nConnection: close\r\n\r\n".utf8)
        if request.head || count == 0 { send(response) }
        else if resource.file == nil { response.append(resource.data); send(response) }
        else { send(response) { $0.stream(resource, remaining: count) } }
    }

    private func stream(_ resource: Resource, remaining: Int64) {
        guard let chunk = try? resource.file?.read(upToCount: Int(min(remaining, 256 * 1024))),
              !chunk.isEmpty else { finish(); return }
        let length = chunk.count
        send(chunk) { client in
            if let video = resource.video { client.event(.sent(client.peer, video, length)) }
            if length < remaining { client.stream(resource, remaining: remaining - Int64(length)) }
            else { client.finish() }
        }
    }

    private func send(_ data: Data, next: ((Client) -> Void)? = nil) {
        deadline = .now() + 90
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self, !self.done else { return }
            guard error == nil, let next else { self.finish(); return }
            next(self)
        })
    }
}
