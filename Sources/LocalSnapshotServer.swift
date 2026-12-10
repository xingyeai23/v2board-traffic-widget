import Foundation
import Network

final class LocalSnapshotServer: @unchecked Sendable {
    static let shared = LocalSnapshotServer()
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.opensource.snapshotserver")
    private var latestData: Data = Data("{}".utf8)

    func update(snapshot: TrafficSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        queue.async { self.latestData = data }
    }

    func start() {
        guard listener == nil else { return }
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params, on: NWEndpoint.Port(rawValue: 48921)!)
            l.newConnectionHandler = { [weak self] conn in self?.handle(connection: conn) }
            l.start(queue: queue)
            self.listener = l
        } catch {
            print("LocalSnapshotServer start error: \(error)")
        }
    }

    private func handle(connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] _, _, _, _ in
            guard let self else { connection.cancel(); return }
            let body = self.latestData
            let header = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            var response = Data(header.utf8)
            response.append(body)
            connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
