import Foundation
import Network
import SwiftUI

/// Receives translations from the broadcast extension, keeps the log, and feeds the floating window.
@MainActor
final class Model: ObservableObject {
    @Published var items: [Translation] = []
    @Published var broadcasting = false
    @Published var status = "قراءة الشاشة موقفة"
    let floating = FloatingSubtitles()

    @Published var fontSize: Double = UserDefaults.standard.object(forKey: "fontSize") as? Double ?? 44 {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize"); refresh() }
    }
    @Published var showEnglish: Bool = UserDefaults.standard.bool(forKey: "showEnglish") {
        didSet { UserDefaults.standard.set(showEnglish, forKey: "showEnglish"); refresh() }
    }

    private var listener: NWListener?
    private var buffers: [ObjectIdentifier: Data] = [:]
    private var started = false
    private let logURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("log.json")

    func start() {
        guard !started else { return }
        started = true
        if let d = try? Data(contentsOf: logURL), let saved = try? JSONDecoder().decode([Translation].self, from: d) { items = saved }
        floating.setup()
        refresh()
        listen()
    }

    func refresh() {
        let recent = items.filter { Date().timeIntervalSince($0.time) < 15 }.suffix(2)
        floating.show(Array(recent), fontSize: fontSize, showEnglish: showEnglish, broadcasting: broadcasting)
    }

    func clear() { items = []; save(); refresh() }

    var logText: String {
        items.map { "\($0.kind.label): \(Renderer.plainArabic($0))\n\($0.english)" }.joined(separator: "\n\n")
    }

    private func save() {
        let keep = Array(items.suffix(800))
        if let d = try? JSONEncoder().encode(keep) { try? d.write(to: logURL, options: .atomic) }
    }

    // MARK: loopback socket

    private func listen() {
        guard let port = NWEndpoint.Port(rawValue: Link.port) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        guard let l = try? NWListener(using: params) else { status = "ما قدرت أفتح الاتصال الداخلي"; return }
        l.newConnectionHandler = { [weak self] c in
            Task { @MainActor in self?.accept(c) }
        }
        l.stateUpdateHandler = { [weak self] st in
            if case .failed = st {
                Task { @MainActor in
                    self?.listener?.cancel(); self?.listener = nil
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    self?.listen()
                }
            }
        }
        l.start(queue: .main)
        listener = l
    }

    private func accept(_ c: NWConnection) {
        c.start(queue: .main)
        receive(c)
    }

    private func receive(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, done, error in
            Task { @MainActor in
                guard let self = self else { return }
                let id = ObjectIdentifier(c)
                if let data = data, !data.isEmpty {
                    var buf = (self.buffers[id] ?? Data()) + data
                    while let nl = buf.firstIndex(of: 10) {
                        let line = buf[buf.startIndex..<nl]
                        buf = Data(buf[buf.index(after: nl)...])
                        if let p = try? JSONDecoder().decode(Packet.self, from: line) { self.handle(p) }
                    }
                    self.buffers[id] = buf
                }
                if done || error != nil { self.buffers[id] = nil; c.cancel() } else { self.receive(c) }
            }
        }
    }

    private func handle(_ p: Packet) {
        switch p.event {
        case .started:
            broadcasting = true; status = "أقرأ الشاشة الحين"
        case .stopped:
            broadcasting = false; status = "قراءة الشاشة موقفة"
        case .status:
            if p.message == "translate-failed" { status = "الترجمة ما ضبطت، تأكد من الإنترنت" }
            else if p.message == "paused" { status = "قراءة الشاشة متوقفة مؤقتاً" }
            else { status = "أقرأ الشاشة الحين" }
        case .translation:
            guard let t = p.translation else { return }
            broadcasting = true; status = "أقرأ الشاشة الحين"
            items.append(t)
            if items.count > 800 { items.removeFirst(items.count - 800) }
            save()
            refresh()
        }
    }
}
