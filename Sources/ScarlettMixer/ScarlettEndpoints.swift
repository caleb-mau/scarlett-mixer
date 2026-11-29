import AppKit
import AudioRouterCore
import CoreAudio
import Foundation
import SwiftUI

@MainActor
final class ScarlettEndpoints: ObservableObject {
    @Published private(set) var available: [String: String] = [:]
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var building: Set<String> = []
    @Published private(set) var message = "Install a bus to select it in macOS and OBS."
    nonisolated static let prefix = "(Scarlett) "
    private var discoveryInProgress = false

    func refresh() {
        guard !discoveryInProgress else { return }
        discoveryInProgress = true
        // Some third-party HAL plug-ins hang on kAudioDevicePropertyStreamConfiguration.
        // Enumerate device names first on a background thread, and NEVER block
        // SwiftUI's main actor on audio device metadata.
        Task.detached(priority: .utility) {
            let found = Self.queryAudioBusNames()
            let present = Self.readInstalledDrivers()
            await MainActor.run {
                if self.available != found { self.available = found }
                if self.installed != present { self.installed = present }
                self.discoveryInProgress = false
            }
        }
    }

    private nonisolated static func queryAudioBusNames() -> [String: String] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr, size > 0 else { return [:] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 && count < 512 else { return [:] }
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids
        ) == noErr else { return [:] }
        var found: [String: String] = [:]
        for id in ids {
            guard let name = readString(id, kAudioObjectPropertyName),
                  name.hasPrefix(Self.prefix),
                  let uid = readString(id, kAudioDevicePropertyDeviceUID) else {
                continue
            }
            found[String(name.dropFirst(Self.prefix.count))] = uid
        }
        return found
    }

    private nonisolated static func readString(
        _ id: AudioObjectID, _ selector: AudioObjectPropertySelector
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: CFString?
        var size = UInt32(MemoryLayout<CFString?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value as String?
    }

    private nonisolated static func readInstalledDrivers() -> Set<String> {
        let folder = "/Library/Audio/Plug-Ins/HAL"
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        var present: Set<String> = []
        for item in files where item.hasSuffix(".driver") {
            let plist = folder + "/" + item + "/Contents/Info.plist"
            if let info = NSDictionary(contentsOfFile: plist),
               let id = info["CFBundleIdentifier"] as? String,
               id.hasPrefix("com.calebmau.scarlettmixer.driver.") {
                present.insert(String(id.dropFirst("com.calebmau.scarlettmixer.driver.".count)))
            }
        }
        return present
    }
    static func key(for name: String) -> String? {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 _-")
        guard name.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              let first = name.first, first.isASCII && first.isLetter,
              name.count <= 40 else { return nil }
        let key = String(name.filter { $0.isASCII &&
            ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
        return key.isEmpty || key.count > 28 ? nil : key
    }
    func isAvailable(_ name: String) -> Bool { available[name] != nil }
    func isInstalled(_ name: String) -> Bool {
        guard let id = Self.key(for: name) else { return false }
        return installed.contains(id.lowercased())
    }
    func uid(_ name: String) -> String? { available[name] }

    /// Official system Installer handles the one-time administrator
    /// authorization and allows selecting only the desired bus endpoints.
    func openAudioSetup() {
        guard let package = Bundle.main.resourceURL?
            .appendingPathComponent("Scarlett-Buses-Choices.pkg"),
            FileManager.default.fileExists(atPath: package.path) else {
            message = "Audio setup package is not bundled. Use the standalone installer."
            return
        }
        message = "Choose the audio buses you actually use in the macOS Installer."
        NSWorkspace.shared.open(package)
    }

    func prepareAll(_ names: [String]) {
        let valid = Array(Set(names)).sorted()
        guard !valid.isEmpty && valid.allSatisfy({ Self.key(for: $0) != nil }) else {
            message = "Invalid bus name."
            return
        }
        guard building.isEmpty else { return }
        building.formUnion(valid)
        message = "Building Scarlett audio buses..."
        let archive = Bundle.main.resourceURL?.appendingPathComponent("ScarlettDeviceTools.tar.gz")
        Task.detached(priority: .userInitiated) {
            let pkg = Self.prepareSet(archive, names: valid)
            await MainActor.run {
                self.building.subtract(valid)
                if let pkg {
                    self.message = "Authorize the bus installer in macOS. Restart your Mac if needed."
                    NSWorkspace.shared.open(pkg)
                } else {
                    self.message = "Device package failed. Check builder log or install Xcode."
                }
            }
        }
    }

    private nonisolated static func prepareSet(_ archive: URL?, names: [String]) -> URL? {
        guard let archive, FileManager.default.fileExists(atPath: archive.path) else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let root = home.appendingPathComponent(".cache/scarlett-mixer/builder", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let tool = root.appendingPathComponent("VirtualDevices/package-set.sh")
            if !FileManager.default.fileExists(atPath: tool.path) {
                guard run("/usr/bin/tar", ["-xzf", archive.path, "-C", root.path]) else {
                    return nil
                }
            }
            guard run("/bin/bash", [tool.path] + names) else { return nil }
            let pkg = home.appendingPathComponent(
                "Library/Application Support/ScarlettMixer/DeviceInstallers/Scarlett-Buses-install.pkg"
            )
            return FileManager.default.fileExists(atPath: pkg.path) ? pkg : nil
        } catch { return nil }
    }

    func prepare(_ name: String, uninstall: Bool = false) {
        if !uninstall && ["Game", "Chat", "Music", "Browser", "System", "Sounds", "Mic"].contains(name),
           let package = Bundle.main.resourceURL?.appendingPathComponent("Scarlett-Buses-Choices.pkg"),
           FileManager.default.fileExists(atPath: package.path) {
            openAudioSetup()
            return
        }
        guard let key = Self.key(for: name) else {
            message = "Use an English bus name with letters, digits or spaces."
            return
        }
        guard !building.contains(name) else { return }
        building.insert(name)
        message = "Preparing device for " + name
        let archive = Bundle.main.resourceURL?.appendingPathComponent("ScarlettDeviceTools.tar.gz")
        Task.detached(priority: .userInitiated) {
            let result = Self.preparePackage(archive, key: key, name: name,
                                             uninstall: uninstall)
            await MainActor.run {
                self.building.remove(name)
                if let result {
                    self.message = "Authorize installer for (Scarlett) " + name +
                        ". Restart macOS if the device does not appear."
                    NSWorkspace.shared.open(result)
                } else {
                    self.message = "Cannot build device. Xcode command-line tools may be required."
                }
            }
        }
    }

    private nonisolated static func preparePackage(
        _ archive: URL?, key: String, name: String, uninstall: Bool
    ) -> URL? {
        guard let archive, FileManager.default.fileExists(atPath: archive.path) else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let root = home.appendingPathComponent(".cache/scarlett-mixer/builder", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let script = root.appendingPathComponent("VirtualDevices/package-device.sh")
            if !FileManager.default.fileExists(atPath: script.path) {
                guard run("/usr/bin/tar", ["-xzf", archive.path, "-C", root.path]) else { return nil }
            }
            guard run("/bin/bash", [script.path, uninstall ? "uninstall" : "install", key, name]) else {
                return nil
            }
            let pkg = home.appendingPathComponent(
                "Library/Application Support/ScarlettMixer/DeviceInstallers/" +
                key + (uninstall ? "-uninstall.pkg" : "-install.pkg")
            )
            return FileManager.default.fileExists(atPath: pkg.path) ? pkg : nil
        } catch { return nil }
    }
    private nonisolated static func run(_ executable: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        let log = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ScarlettMixer/device-builder.log")
        if !FileManager.default.fileExists(atPath: log.path) {
            FileManager.default.createFile(atPath: log.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: log) {
            try? handle.seekToEnd()
            p.standardOutput = handle
            p.standardError = handle
        }
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch { return false }
    }
}

@MainActor
final class ScarlettBusBridge: ObservableObject {
    @Published private(set) var status = "Install a Scarlett audio bus"
    @Published private(set) var running = false
    private var process: Process?
    private var outputUID: String?
    private var activeEndpoints = 0
    private var lastStart: Date = .distantPast

    func refresh(device: ScarlettDevice?, endpoints: Int) {
        guard endpoints > 0, let uid = device?.audioUID else {
            if process?.isRunning == true { stop() }
            status = endpoints > 0 ? "Connect your Scarlett" : "Install a bus to begin mixing"
            return
        }
        if process?.isRunning == true && outputUID == uid &&
           activeEndpoints == endpoints { return }
        if process?.isRunning == true { stop() }
        guard Date().timeIntervalSince(lastStart) > 15 else { return }
        let helper = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Helpers/scarlett-bridge")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            status = "Audio bridge is not packaged."
            return
        }
        let p = Process()
        p.executableURL = helper
        p.arguments = [uid, StudioModel.supportFolder.appendingPathComponent("bridge-gains.txt").path]
        let log = StudioModel.supportFolder.appendingPathComponent("bridge.log")
        if !FileManager.default.fileExists(atPath: log.path) {
            FileManager.default.createFile(atPath: log.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: log) {
            try? handle.seekToEnd()
            p.standardOutput = handle
            p.standardError = handle
        }
        do {
            lastStart = Date()
            try p.run()
            process = p
            outputUID = uid
            activeEndpoints = endpoints
            status = "Mixing buses to Scarlett"
            running = true
        } catch {
            status = "Bridge failed: " + error.localizedDescription
            running = false
        }
    }
    func stop() {
        if process?.isRunning == true { process?.terminate() }
        process = nil
        outputUID = nil
        activeEndpoints = 0
        running = false
    }
    func updateGains(groups: [String], levels: [String: Double], muted: Set<String>) {
        let lines = groups.map { group in
            let level: Double = muted.contains(group) ? 0 : levels[group] ?? 1
            return group + " " + String(max(0, min(1, level)))
        }
        let file = StudioModel.supportFolder.appendingPathComponent("bridge-gains.txt")
        try? (lines.joined(separator: "\n") + "\n")
            .write(to: file, atomically: true, encoding: .utf8)
    }
}
