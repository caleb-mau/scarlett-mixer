import AudioRouterCore
import Foundation
import Network

/// Local Stream Deck API. Never binds to a LAN address.
@MainActor
final class LocalControl {
    static nonisolated let port: UInt16 = 17861
    private weak var studio: StudioModel?
    private let router: RouterManager
    private var listener: NWListener?

    init(studio: StudioModel, router: RouterManager) {
        self.studio = studio
        self.router = router
    }

    func start() throws {
        guard listener == nil else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(
            host: .ipv4(.loopback),
            port: NWEndpoint.Port(rawValue: Self.port)!
        )
        let server = try NWListener(using: parameters)
        server.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global(qos: .userInitiated))
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
                bytes, _, _, _ in
                let request = String(decoding: bytes ?? Data(), as: UTF8.self)
                Task { @MainActor [weak self] in
                    let response = self?.respond(to: request) ?? (503, "Not ready")
                    let body = response.1
                    let jsonContent = request.contains("GET /state ")
                    let contentType = jsonContent ? "application/json" : "text/plain"
                    let reply = "HTTP/1.1 \(response.0) STATUS\r\n" +
                        "Content-Type: \(contentType); charset=utf-8\r\n" +
                        "Content-Length: \(body.utf8.count)\r\n" +
                        "Connection: close\r\n\r\n" + body
                    connection.send(content: Data(reply.utf8),
                                    completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        server.start(queue: .global(qos: .utility))
        listener = server
    }

    private func respond(to request: String) -> (Int, String) {
        guard let studio else { return (503, "Not ready") }
        let headers = request.components(separatedBy: "\r\n")
        guard headers.contains(where: {
            let h = $0.lowercased()
            return h == "host: localhost:17861" || h == "host: 127.0.0.1:17861"
        }) else { return (403, "Local access only") }
        guard !headers.contains(where: { $0.lowercased().hasPrefix("origin:") }) else {
            return (403, "Web origins not permitted")
        }
        let first = headers.first?.split(separator: " ") ?? []
        guard first.count >= 2,
              let url = URLComponents(string: "http://localhost" + first[1]) else {
            return (400, "Invalid request")
        }
        if first[0] == "GET", url.path == "/health" {
            return (200, "Scarlett Mixer ready")
        }
        if first[0] == "GET", url.path == "/state" {
            // Read-only snapshot for Stream Deck key and dial synchronization.
            let state: [String: Any] = [
                "version": 1,
                "groups": studio.groups,
                "levels": Dictionary(uniqueKeysWithValues: studio.groups.map {
                    ($0, studio.level(for: $0))
                }),
                "muted": studio.groups.filter { studio.isMuted($0) },
                "routes": Dictionary(uniqueKeysWithValues: studio.appGroups.map {
                    ($0, studio.output(for: $0))
                }),
                "scenes": studio.scenes.map { ["id": $0.id.uuidString, "name": $0.name] },
                "pads": studio.pads.enumerated().map {
                    ["index": $0.offset, "name": $0.element.label] as [String: Any]
                },
                "scarlettConnected": studio.selectedScarlettUID != nil
            ]
            guard let bytes = try? JSONSerialization.data(
                withJSONObject: state, options: [.sortedKeys]),
                let result = String(data: bytes, encoding: .utf8) else {
                return (500, "State unavailable")
            }
            return (200, result)
        }
        guard first[0] == "POST" else { return (405, "POST required") }
        let path = url.path.split(separator: "/").map(String.init)
        let value = url.queryItems?.first(where: { $0.name == "value" })?.value
        if path.count == 3, path[0] == "channel",
           let name = studio.groups.first(where: { $0.lowercased() == path[1] }) {
            if path[2] == "volume", let value, let level = Double(value),
               level.isFinite, (0...1).contains(level) {
                studio.setLevel(level, group: name, router: router)
                return (200, "Set \(name) \(level)")
            }
            if path[2] == "mute", let value, ["0", "1"].contains(value) {
                studio.setMute(value == "1", group: name, router: router)
                return (200, "Set \(name) mute \(value)")
            }
        }
        if path.count == 2, path[0] == "route",
           let group = studio.appGroups.first(where: { $0.lowercased() == path[1] }),
           let target = url.queryItems?.first(where: { $0.name == "destination" })?.value,
           ["system", "scarlett", "bus"].contains(target) {
            studio.setOutput(target, for: group, router: router)
            return studio.output(for: group) == target
                ? (200, "Routed \(group) to \(target)")
                : (409, "Scarlett is unavailable")
        }
        if path.count == 2, path[0] == "scene" {
            let name = url.queryItems?.first(where: { $0.name == "name" })?.value
            let scene = studio.scenes.first(where: { $0.id.uuidString == path[1] })
                ?? studio.scenes.first(where: {
                    name != nil && $0.name.caseInsensitiveCompare(name!) == .orderedSame
                })
            if let scene {
                studio.loadScene(scene.id, router: router)
                return (200, "Loaded scene \(scene.name)")
            }
            return (404, "Scene not found")
        }
        if path.count == 2, path[0] == "pad",
           let index = Int(path[1]), studio.pads.indices.contains(index) {
            studio.playSound(index)
            return (200, "Triggered sound \(index)")
        }
        return (404, "Unknown control")
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }
}
