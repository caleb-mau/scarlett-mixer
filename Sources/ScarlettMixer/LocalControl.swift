import AudioRouterCore
import Foundation
import Network

/// Small loopback-only HTTP endpoint for local hardware controllers such as Stream Deck.
/// No LAN listener and no driver installation/update endpoints.
@MainActor
final class LocalControl {
    private var listener: NWListener?
    private weak var studio: StudioModel?
    private let router: RouterManager
    static let port: UInt16 = 17861

    init(studio: StudioModel, router: RouterManager) {
        self.studio = studio
        self.router = router
    }

    func start() throws {
        guard listener == nil else { return }
        let parameters = NWParameters.tcp
        guard let port = NWEndpoint.Port(rawValue: Self.port) else { return }
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        let socket = try NWListener(using: parameters)
        let advertisedPort = Self.port
        socket.stateUpdateHandler = { state in
            switch state {
            case .ready: NSLog("Scarlett Mixer local HTTP ready: 127.0.0.1:%d", Int(advertisedPort))
            case .failed(let error): NSLog("Scarlett Mixer local HTTP failed: %@", String(describing: error))
            default: break
            }
        }
        socket.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global(qos: .userInitiated))
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
                bytes, _, _, _ in
                let request = String(data: bytes ?? Data(), encoding: .utf8) ?? ""
                Task { @MainActor [weak self] in
                    let reply = self?.handle(request) ?? (503, "Mixer not available")
                    let message = "HTTP/1.1 \(reply.0) \(reply.0 == 200 ? "OK" : "Error")\r\n"
                        + "Content-Type: text/plain; charset=utf-8\r\n"
                        + "Content-Length: \(reply.1.utf8.count)\r\n"
                        + "Connection: close\r\n\r\n" + reply.1
                    connection.send(content: Data(message.utf8),
                                    completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        socket.start(queue: .global(qos: .utility))
        listener = socket
    }

    private func handle(_ request: String) -> (Int, String) {
        guard let studio else { return (503, "Mixer unavailable") }
        guard let first = request.components(separatedBy: "\r\n").first else {
            return (400, "Empty request")
        }
        // Reject browser cross-origin POSTs and DNS-rebinding Host headers.
        let headers = request.components(separatedBy: "\r\n")
        if headers.contains(where: { $0.lowercased().hasPrefix("origin:") }) {
            return (403, "Cross-origin requests are not allowed")
        }
        guard headers.contains(where: {
            let h = $0.lowercased()
            return h == "host: 127.0.0.1:17861" || h == "host: localhost:17861"
        }) else {
            return (403, "Only local hosts are allowed")
        }
        let words = first.split(separator: " ")
        guard words.count >= 2 else { return (400, "Malformed request") }
        let method = String(words[0])
        let urlString = String(words[1])
        guard let components = URLComponents(string: "http://localhost" + urlString) else {
            return (400, "Invalid path")
        }
        let path = components.path.split(separator: "/").map(String.init)
        if method == "GET", path == ["health"] {
            return (200, "Scarlett Mixer API: ready")
        }
        guard method == "POST" else { return (405, "POST required") }
        if path.count == 3, path[0] == "channel", path[2] == "volume" {
            guard let bus = studio.buses.first(where: { $0.rawValue == path[1] }),
                  let number = components.queryItems?.first(where: { $0.name == "value" })?.value,
                  let gain = Double(number), gain.isFinite, gain >= 0, gain <= 1 else {
                return (400, "Use a valid bus and value from 0 to 1")
            }
            studio.setBusGain(gain, for: bus, router: router)
            return (200, "Volume \(bus.title) \(gain)")
        }
        if path.count == 3, path[0] == "channel", path[2] == "mute" {
            guard let bus = studio.buses.first(where: { $0.rawValue == path[1] }),
                  let value = components.queryItems?.first(where: { $0.name == "value" })?.value,
                  ["0", "1"].contains(value) else {
                return (400, "Use a valid bus and value 0 or 1")
            }
            studio.setBusMuted(value == "1", for: bus, router: router)
            return (200, "Mute \(bus.title) \(value)")
        }
        if path.count == 2, path[0] == "pad", let index = Int(path[1]),
           studio.pads.indices.contains(index) {
            studio.playPad(index, router: router)
            return (200, "Triggered sound pad \(index)")
        }
        if path == ["effects-to-mic"] {
            guard let number = components.queryItems?.first(where: { $0.name == "value" })?.value,
                  let gain = Double(number), gain.isFinite, gain >= 0, gain <= 1 else {
                return (400, "Use a value from 0 to 1")
            }
            studio.setEffectsToMic(gain)
            return (200, "Effects to mic \(gain)")
        }
        return (404, "No matching audio control")
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }
}
