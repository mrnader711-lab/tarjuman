import Foundation
import Network

/// Sends packets to the ترجمان app over a loopback socket, reconnecting if the app wasn't ready.
final class Sender {
    private let q = DispatchQueue(label: "tarjuman.link")
    private var conn: NWConnection?
    private var ready = false
    private var stopped = false
    private var pending: [Data] = []
    private let encoder = JSONEncoder()

    func start() { q.async { self.stopped = false; self.connect() } }

    func stop() {
        q.asyncAfter(deadline: .now() + 0.3) {  // let the "stopped" packet go first
            self.stopped = true
            self.conn?.cancel()
            self.conn = nil
        }
    }

    func send(_ packet: Packet) {
        guard var data = try? encoder.encode(packet) else { return }
        data.append(10)
        q.async {
            self.pending.append(data)
            if self.pending.count > 40 { self.pending.removeFirst(self.pending.count - 40) }
            self.flush()
        }
    }

    private func connect() {
        guard !stopped, conn == nil, let port = NWEndpoint.Port(rawValue: Link.port) else { return }
        let c = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        conn = c
        ready = false
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self = self, let c = c, c === self.conn else { return }
            switch state {
            case .ready:
                self.ready = true
                self.flush()
            case .waiting:
                c.cancel()
            case .failed, .cancelled:
                self.ready = false
                self.conn = nil
                self.q.asyncAfter(deadline: .now() + 1) { self.connect() }
            default: break
            }
        }
        c.start(queue: q)
    }

    private func flush() {
        guard let c = conn else { connect(); return }
        guard ready else { return }
        for d in pending { c.send(content: d, completion: .contentProcessed { _ in }) }
        pending.removeAll()
    }
}
