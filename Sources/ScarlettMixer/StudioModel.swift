import AppKit
import AudioRouterCore
import Combine
import Foundation
import SwiftUI

struct Bus: Hashable, Codable, Identifiable {
    let rawValue: String
    init(_ value: String) { self.rawValue = value }
    static let mic = Bus("mic")
    static let game = Bus("game")
    static let chat = Bus("chat")
    static let music = Bus("music")
    static let system = Bus("system")
    static let effects = Bus("effects")
    static let defaults: [Bus] = [.mic, .game, .chat, .music, .system, .effects]

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .mic: return "mic.fill"
        case .game: return "gamecontroller.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .music: return "music.note"
        case .system: return "desktopcomputer"
        case .effects: return "waveform"
        default: return "slider.vertical.3"
        }
    }
    var tint: Color {
        switch self {
        case .mic: return Color(red: 1, green: 0.37, blue: 0.39)
        case .game: return Color(red: 0.36, green: 0.77, blue: 1)
        case .chat: return Color(red: 0.68, green: 0.50, blue: 1)
        case .music: return Color(red: 0.39, green: 0.91, blue: 0.69)
        case .system: return Color(red: 1, green: 0.70, blue: 0.40)
        case .effects: return Color(red: 1, green: 0.44, blue: 0.72)
        default: return Color(red: 0.47, green: 0.79, blue: 0.83)
        }
    }
    static let appSources: [Bus] = [.game, .chat, .music, .system]
}

struct SoundPad: Identifiable, Codable {
    var id = UUID()
    var label: String
    var path: String?
}

private struct StudioSettings: Codable {
    var customBuses: [Bus]
    var effectsToMic: Double
    var outputUID: String?
    var assignments: [String: Bus]
    var enabled: Set<String>
    var busGains: [Bus: Double]
    var appGains: [String: Double]
    var mutedBuses: Set<Bus>
    var pads: [SoundPad]
}

@MainActor
final class StudioModel: ObservableObject {
    @Published private(set) var outputUID: String?
    @Published private(set) var customBuses: [Bus] = []
    @Published private(set) var assignments: [String: Bus] = [:]
    @Published private(set) var enabled: Set<String> = []
    @Published private(set) var busGains: [Bus: Double] = [:]
    @Published private(set) var appGains: [String: Double] = [:]
    @Published private(set) var mutedBuses: Set<Bus> = []
    @Published private(set) var pads: [SoundPad] = [
        SoundPad(label: "AIRHORN"), SoundPad(label: "POP"),
        SoundPad(label: "BOING"), SoundPad(label: "ALERT")
    ]
    @Published private(set) var effectsToMic: Double = 0
    @Published private(set) var levels: [Bus: Double] = [:]
    @Published private(set) var buildingDevices: Set<Bus> = []
    @Published private(set) var bridgeActive = false
    private var deviceBuilders: [Bus: Process] = [:]
    @Published var status = "No app routing is active until you enable a source."
    private var bridge: Process?
    private var localControl: LocalControl?

    func startController(in router: RouterManager) {
        guard localControl == nil else { return }
        let server = LocalControl(studio: self, router: router)
        do {
            try server.start()
            localControl = server
        } catch {
            status = "Stream Deck API could not start: " + error.localizedDescription
        }
    }
    @Published var showFileImporter = false
    @Published var importingPadIndex = 0

    private var playingSounds: [NSSound] = []

    static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ScarlettMixer", isDirectory: true)
    }
    static var routeURL: URL { supportDir.appendingPathComponent("routes.json") }
    private static var settingsURL: URL { supportDir.appendingPathComponent("studio.json") }

    init() {
        try? FileManager.default.createDirectory(at: Self.supportDir,
                                                 withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: Self.settingsURL),
           let saved = try? JSONDecoder().decode(StudioSettings.self, from: data) {
            outputUID = saved.outputUID
            customBuses = saved.customBuses
            effectsToMic = saved.effectsToMic
            assignments = saved.assignments
            enabled = saved.enabled
            busGains = saved.busGains
            appGains = saved.appGains
            mutedBuses = saved.mutedBuses
            pads = saved.pads
        }
    }

    var buses: [Bus] { Bus.defaults + customBuses }

    func addBus(named name: String) -> Bus? {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased().replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard !normalized.isEmpty, !buses.contains(Bus(normalized)) else {
            status = "Choose a unique channel name."
            return nil
        }
        let bus = Bus(normalized)
        customBuses.append(bus)
        persist()
        status = "Created channel: " + normalized
        return bus
    }

    func buildDevice(for bus: Bus) { runDeviceAction("install", bus: bus) }
    func removeDevice(for bus: Bus) { runDeviceAction("uninstall", bus: bus) }

    private func runDeviceAction(_ mode: String, bus: Bus) {
        guard !buildingDevices.contains(bus) else { return }
        let executable = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Resources/DeviceTools/build-custom-device.sh")
        guard FileManager.default.fileExists(atPath: executable.path) else {
            status = "Device builder is missing from the app."
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [executable.path, mode, bus.title]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let pkg = Self.supportDir.appendingPathComponent(
            "DeviceInstallers/\(bus.title)-\(mode).pkg")
        process.terminationHandler = { [weak self] finished in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let log = String(decoding: data, as: UTF8.self)
            Task { @MainActor [weak self] in
                self?.buildingDevices.remove(bus)
                self?.deviceBuilders.removeValue(forKey: bus)
                if finished.terminationStatus == 0,
                   FileManager.default.fileExists(atPath: pkg.path) {
                    self?.status = "Driver package ready. Approve the macOS Installer when audio is idle."
                    NSWorkspace.shared.open(pkg)
                } else {
                    self?.status = "Driver build failed: " + String(log.suffix(200))
                }
            }
        }
        do {
            try process.run()
            deviceBuilders[bus] = process
            buildingDevices.insert(bus)
            status = "Building " + bus.title + " audio device…"
        } catch {
            status = "Could not launch device builder: " + error.localizedDescription
        }
    }

    func removeBus(_ bus: Bus, router: RouterManager) {
        guard customBuses.contains(bus) else { return }
        for key in assignments.keys where assignments[key] == bus {
            assignments[key] = .system
            if enabled.contains(key) { apply(key, router: router) }
        }
        customBuses.removeAll { $0 == bus }
        busGains.removeValue(forKey: bus)
        mutedBuses.remove(bus)
        persist()
        status = "Deleted channel: " + bus.title
    }

    func virtualDevice(for bus: Bus, router: RouterManager) -> AudioDevice? {
        router.outputDevices.first {
            $0.uid == bus.title + "_UID" && $0.canOutput
        }
    }

    func startBridge(in router: RouterManager) {
        if bridgeActive { return }
        guard router.outputDevices.contains(where: { $0.uid == "Game_UID" }) else {
            status = "Install the virtual audio devices before enabling the bridge."
            return
        }
        guard let output = selectedOutput(in: router) else {
            status = "Select the physical output device first."
            return
        }
        let executable = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/scarlett-bridge")
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            status = "Audio bridge executable is not packaged."
            return
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = [output.uid, Self.supportDir.appendingPathComponent("bridge-levels.txt").path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            Task { @MainActor [weak self] in
                guard self?.bridge === finished else { return }
                self?.bridgeActive = false
                self?.bridge = nil
                self?.status = "Audio bridge stopped (exit code \(finished.terminationStatus))."
                for key in self?.enabled ?? [] {
                    self?.apply(key, router: router)
                }
            }
        }
        do {
            try process.run()
            bridge = process
            bridgeActive = true
            for key in enabled { apply(key, router: router) }
            status = "Virtual audio devices now mix into the Scarlett output."
        } catch {
            status = "Could not start audio bridge: " + error.localizedDescription
        }
    }

    func stopBridge(in router: RouterManager) {
        // Route apps back to the physical interface before stopping the bridge.
        bridgeActive = false
        for key in enabled { apply(key, router: router) }
        bridge?.terminate()
        bridge = nil
        status = "Virtual bridge stopped. Managed apps restored to Scarlett output."
    }

    func selectedOutput(in router: RouterManager) -> AudioDevice? {
        if let outputUID,
           let device = router.outputDevices.first(where: { $0.uid == outputUID }) {
            return device
        }
        return router.outputDevices.first(where: { $0.name.contains("Scarlett") })
    }

    func restore(in router: RouterManager) {
        if outputUID == nil, let scarlett = selectedOutput(in: router) {
            outputUID = scarlett.uid
            persist()
        }
        for app in router.apps where enabled.contains(app.key) {
            apply(app.key, router: router)
        }
    }

    func bus(for key: String) -> Bus { assignments[key] ?? .system }
    func busGain(_ bus: Bus) -> Double { busGains[bus] ?? 1 }
    func appGain(_ key: String) -> Double { appGains[key] ?? 1 }
    func isEnabled(_ key: String) -> Bool { enabled.contains(key) }
    func isMuted(_ bus: Bus) -> Bool { mutedBuses.contains(bus) }

    func setOutput(_ uid: String, router: RouterManager) {
        outputUID = uid
        persist()
        if bridgeActive { stopBridge(in: router); startBridge(in: router) }
        else { for key in enabled { apply(key, router: router) } }
    }

    func setBus(_ bus: Bus, for key: String, router: RouterManager) {
        assignments[key] = bus
        persist()
        if enabled.contains(key) { apply(key, router: router) }
    }

    func setEnabled(_ active: Bool, for key: String, router: RouterManager) {
        if active {
            guard selectedOutput(in: router) != nil else {
                status = "Select a valid output device before routing an app."
                return
            }
            enabled.insert(key)
            apply(key, router: router)
        } else {
            enabled.remove(key)
            router.reset(key: key)
            status = "Restored this app to normal macOS audio routing."
        }
        persist()
    }

    func peak(for bus: Bus) -> Double { levels[bus] ?? 0.0 }

    func refreshMeters() {
        guard bridgeActive else {
            if !levels.isEmpty { levels = [:] }
            return
        }
        let file = Self.supportDir.appendingPathComponent("bridge-meters.txt")
        guard let content = try? String(contentsOf: file, encoding: .utf8) else { return }
        var updated: [Bus: Double] = [:]
        for line in content.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let peak = Double(parts[1]), peak.isFinite else { continue }
            updated[Bus(String(parts[0]).lowercased())] = max(0, min(1, peak))
        }
        levels = updated
    }

    func setEffectsToMic(_ value: Double) {
        effectsToMic = max(0, min(1, value))
        persist()
    }

    func setBusGain(_ value: Double, for bus: Bus, router: RouterManager) {
        busGains[bus] = max(0, min(1, value))
        persist()
        updateBus(bus, router: router)
    }

    func setAppGain(_ value: Double, for key: String, router: RouterManager) {
        appGains[key] = max(0, min(1, value))
        persist()
        if enabled.contains(key) { apply(key, router: router) }
    }

    func setBusMuted(_ muted: Bool, for bus: Bus, router: RouterManager) {
        if muted { mutedBuses.insert(bus) } else { mutedBuses.remove(bus) }
        persist()
        updateBus(bus, router: router)
    }

    private func updateBus(_ bus: Bus, router: RouterManager) {
        for key in enabled where self.bus(for: key) == bus {
            apply(key, router: router)
        }
    }

    private func apply(_ key: String, router: RouterManager) {
        guard let output = selectedOutput(in: router) else { return }
        let bus = self.bus(for: key)
        let virtual = bridgeActive ? virtualDevice(for: bus, router: router) : nil
        router.setOutputDevice(virtual?.uid ?? output.uid, forKey: key)
        router.setVolume(Float((virtual == nil ? busGain(bus) : 1) * appGain(key)), forKey: key)
        router.setMuted(isMuted(bus), forKey: key)
        status = "Routed selected apps to " + output.name + "."
    }

    func importSound(_ url: URL, to index: Int) {
        guard pads.indices.contains(index) else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let folder = Self.supportDir.appendingPathComponent("Samples", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: file)
            pads[index].path = file.path
            pads[index].label = url.deletingPathExtension().lastPathComponent
                .prefix(15).uppercased()
            persist()
            status = "Imported audio pad: " + pads[index].label
        } catch {
            status = "Import failed: " + error.localizedDescription
        }
    }

    func playPad(_ index: Int, router: RouterManager) {
        guard pads.indices.contains(index), let path = pads[index].path else {
            status = "Import an audio file into this pad first."
            return
        }
        guard let sound = NSSound(contentsOfFile: path, byReference: true) else {
            status = "Unable to open sound: " + pads[index].label
            return
        }
        if bridgeActive, let effects = virtualDevice(for: .effects, router: router) {
            sound.playbackDeviceIdentifier = effects.uid
        } else if let output = selectedOutput(in: router) {
            sound.playbackDeviceIdentifier = output.uid
        }
        sound.volume = bridgeActive ? 1 : Float(busGain(.effects))
        playingSounds = playingSounds.filter { $0.isPlaying }
        playingSounds.append(sound)
        if !sound.play() {
            status = "Audio playback failed. Check the output device."
        } else {
            status = "Sound effect playing to " + (selectedOutput(in: router)?.name ?? "system output")
        }
    }

    func resetAll(in router: RouterManager) {
        for key in enabled { router.reset(key: key) }
        enabled.removeAll()
        persist()
        status = "All managed apps restored to native macOS routing."
    }

    private func persist() {
        let snapshot = StudioSettings(customBuses: customBuses, effectsToMic: effectsToMic, outputUID: outputUID,
                                      assignments: assignments,
                                      enabled: enabled,
                                      busGains: busGains,
                                      appGains: appGains,
                                      mutedBuses: mutedBuses,
                                      pads: pads)
        do {
            var lines: [String] = []
            for bus in buses {
                let value = mutedBuses.contains(bus) ? 0.0 : busGain(bus)
                lines.append("\(bus.title) \(value)")
            }
            lines.append("EffectsToMic \(effectsToMic)")
            try (lines.joined(separator: "\n") + "\n")
                .write(to: Self.supportDir.appendingPathComponent("bridge-levels.txt"),
                       atomically: true, encoding: .utf8)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: Self.settingsURL, options: .atomic)
        } catch {
            status = "Could not save settings: " + error.localizedDescription
        }
    }
}
