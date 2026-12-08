import Foundation
import Network
import QuotaCore

final class LocalServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.aiquota.http")
    private let lock = NSLock()
    private var snapshot = Data()
    private var listener: NWListener?
    private var connections = 0
    var onClaude: ((Data) -> Void)?
    var onFailure: ((String) -> Void)?

    func setSnapshot(_ value: QuotaSnapshot) throws {
        let encoded = try JSONEncoder().encode(value)
        lock.withLock { snapshot = encoded }
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: LocalEndpoint.port)!)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.onFailure?("ウィジェットとのローカル通信を開始できません。別のAI残量アプリが起動していないか確認してください") }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, self.connections < 24 else { connection.cancel(); return }
            self.connections += 1
            let session = HTTPSession(connection: connection, queue: self.queue)
            session.onRequest = { [weak self] request in
                guard let self else { return (503, Data()) }
                if request.method == "GET", request.path == "/snapshot" {
                    return (200, self.lock.withLock { self.snapshot })
                }
                if request.method == "POST", request.path == "/claude" {
                    guard let windows = try? QuotaParser.claude(request.body), !windows.isEmpty else { return (422, Data()) }
                    self.onClaude?(request.body)
                    return (200, Data("{}".utf8))
                }
                return (404, Data())
            }
            session.onEnd = { [weak self] in self?.connections -= 1 }
            session.start()
        }
        listener.start(queue: queue)
    }
}

private final class HTTPSession: @unchecked Sendable {
    let connection: NWConnection
    let queue: DispatchQueue
    var onRequest: ((LocalHTTPRequest) -> (Int, Data))?
    var onEnd: (() -> Void)?
    private var input = Data()
    private var hasEnded = false
    init(connection: NWConnection, queue: DispatchQueue) { self.connection = connection; self.queue = queue }

    func start() {
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 4) { self.end() }
        receive()
    }
    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [self] data, _, complete, error in
            guard !hasEnded else { return }
            if let data { input.append(data) }
            do {
                if let request = try LocalHTTPRequest.parse(input) {
                    let response = onRequest?(request) ?? (503, Data())
                    send(status: response.0, body: response.1)
                } else if complete || error != nil { end() }
                else { receive() }
            } catch { send(status: 400, body: Data()) }
        }
    }
    private func send(status: Int, body: Data) {
        let header = "HTTP/1.1 \(status) \(status == 200 ? "OK" : "Error")\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\n\r\n"
        connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { [self] _ in end() })
    }
    private func end() {
        guard !hasEnded else { return }
        hasEnded = true; connection.cancel(); onEnd?()
    }
}
