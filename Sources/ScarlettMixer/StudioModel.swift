import AppKit
import AudioRouterCore
import Foundation
import SwiftUI

struct SoundPad: Identifiable, Codable {
    var id = UUID()
    var label: String
    var filePath: String?
}

struct StudioScene: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var createdAt: Date
    var groups: [String]
    var assignments: [String: String]
    var groupLevels: [String: Double]
    var appLevels: [String: Double]
    var muted: Set<String>
    var groupOutputs: [String: String]
}

private struct SimpleMixerSettings: Codable {
    var groups: [String]
    var assignments: [String: String]
    var groupLevels: [String: Double]
    var appLevels: [String: Double]
    var muted: Set<String>
    var pads: [SoundPad]
    // Backwards-compatible with settings saved by the original basic mixer.
    var groupOutputs: [String: String]?
}

/// Device selection and Core Audio HAL driver management are intentionally absent.
/// The native macOS process taps only become active when an app needs a custom level.
@MainActor
final class StudioModel: ObservableObject {
    static let defaults = ["Game", "Chat", "Music", "Browser", "System", "Sounds"]

    @Published private(set) var groups = defaults
    @Published private(set) var assignments: [String: String] = [:]
    @Published private(set) var groupLevels: [String: Double] = [:]
    @Published private(set) var appLevels: [String: Double] = [:]
    @Published private(set) var muted: Set<String> = []
    @Published private(set) var pads: [SoundPad] = [
        SoundPad(label: "Sound 1"),
        SoundPad(label: "Sound 2"),
        SoundPad(label: "Sound 3"),
        SoundPad(label: "Sound 4")
    ]
    @Published var selectedPadForImport: Int?
    @Published var message = "Ready"
    @Published private(set) var scenes: [StudioScene] = []
    @Published private(set) var groupOutputs: [String: String] = [:]
    @Published private(set) var selectedScarlettUID: String?
    @Published private(set) var availableBusUIDs: [String: String] = [:]

    private var playing: [NSSound] = []
    private var processedApps: Set<String> = []
    private var localControl: LocalControl?

    static var supportFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ScarlettMixer", isDirectory: true)
    }
    private static var settingsURL: URL {
        supportFolder.appendingPathComponent("simple-mixer.json")
    }
    private static var scenesURL: URL {
        supportFolder.appendingPathComponent("scenes.json")
    }
    static var routeURL: URL {
        supportFolder.appendingPathComponent("simple-router.json")
    }

    init() {
        try? FileManager.default.createDirectory(at: Self.supportFolder,
                                                 withIntermediateDirectories: true)
        if let saved = try? Data(contentsOf: Self.settingsURL),
           let s = try? JSONDecoder().decode(SimpleMixerSettings.self, from: saved) {
            groups = s.groups
            assignments = s.assignments
            groupLevels = s.groupLevels
            appLevels = s.appLevels
            muted = s.muted
            pads = s.pads
            groupOutputs = s.groupOutputs ?? [:]
        }
        if let saved = try? Data(contentsOf: Self.scenesURL),
           let restored = try? JSONDecoder().decode([StudioScene].self, from: saved) {
            scenes = restored
        }
    }

    var appGroups: [String] { groups.filter { $0 != "Sounds" } }
    func group(for key: String) -> String { assignments[key] ?? "System" }
    func level(for group: String) -> Double { groupLevels[group] ?? 1 }
    func appLevel(for key: String) -> Double { appLevels[key] ?? 1 }
    func isMuted(_ group: String) -> Bool { muted.contains(group) }

    func output(for group: String) -> String {
        let destination = groupOutputs[group] ?? "system"
        return ["system", "scarlett", "bus"].contains(destination)
            ? destination : "system"
    }

    /// The hardware output destination may change without altering the
    /// system-wide macOS default playback device.
    func useScarlett(_ uid: String?, router: RouterManager) {
        guard selectedScarlettUID != uid else { return }
        selectedScarlettUID = uid
        for app in router.apps { apply(app.key, router: router) }
    }

    func updateBuses(_ endpoints: [String: String], router: RouterManager) {
        guard availableBusUIDs != endpoints else { return }
        availableBusUIDs = endpoints
        for app in router.apps where output(for: group(for: app.key)) == "bus" {
            apply(app.key, router: router)
        }
    }

    func setOutput(_ destination: String, for group: String, router: RouterManager) {
        guard ["system", "scarlett", "bus"].contains(destination),
              groups.contains(group), group != "Sounds" else { return }
        if destination == "scarlett" && selectedScarlettUID == nil {
            message = "Connect a Scarlett before routing directly to its output."
            return
        }
        if destination == "bus" && availableBusUIDs[group] == nil {
            message = "Install the (Scarlett) " + group + " audio device first."
            return
        }
        groupOutputs[group] = destination
        applyGroup(group, router: router)
        persist()
        message = group + " routed to " +
            (destination == "bus" ? "(Scarlett) " + group :
             destination == "scarlett" ? "Scarlett outputs 1-2" : "macOS default output")
    }

    func addGroup(_ rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 24,
              !groups.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            message = "Choose a unique channel name."
            return
        }
        groups.append(name)
        persist()
        message = "Added \(name)"
    }

    func deleteGroup(_ name: String, router: RouterManager) {
        guard !Self.defaults.contains(name) else { return }
        groups.removeAll { $0 == name }
        groupLevels.removeValue(forKey: name)
        groupOutputs.removeValue(forKey: name)
        muted.remove(name)
        for (key, value) in assignments where value == name {
            assignments[key] = "System"
            apply(key, router: router)
        }
        persist()
    }

    func setGroup(_ group: String, for key: String, router: RouterManager) {
        guard groups.contains(group), group != "Sounds" else { return }
        assignments[key] = group
        apply(key, router: router)
        persist()
    }

    func setLevel(_ value: Double, group: String, router: RouterManager) {
        groupLevels[group] = max(0, min(1, value))
        if group != "Sounds" { applyGroup(group, router: router) }
        persist()
    }

    func setAppLevel(_ value: Double, appKey: String, router: RouterManager) {
        appLevels[appKey] = max(0, min(1, value))
        apply(appKey, router: router)
        persist()
    }

    func setMute(_ active: Bool, group: String, router: RouterManager) {
        if active { muted.insert(group) } else { muted.remove(group) }
        if group != "Sounds" { applyGroup(group, router: router) }
        persist()
    }

    func refreshKnownApps(_ apps: [RoutedApp], router: RouterManager) {
        // Only recompute when a process appears for the first time in this session.
        // Reapplying on every RouterManager published update can cause a tap loop.
        for app in apps where !processedApps.contains(app.key) {
            processedApps.insert(app.key)
            if assignments[app.key] != nil || appLevels[app.key] != nil {
                apply(app.key, router: router)
            }
        }
    }

    func restore(router: RouterManager) {
        for app in router.apps {
            if assignments[app.key] != nil || appLevels[app.key] != nil {
                apply(app.key, router: router)
            }
            processedApps.insert(app.key)
        }
    }

    func disconnect(router: RouterManager) {
        for app in router.apps { router.reset(key: app.key) }
        processedApps.removeAll()
        message = "Scarlett disconnected. Audio settings are saved."
    }

    private func applyGroup(_ group: String, router: RouterManager) {
        for app in router.apps where self.group(for: app.key) == group {
            apply(app.key, router: router)
        }
    }

    private func apply(_ key: String, router: RouterManager) {
        let groupName = group(for: key)
        let destination = output(for: groupName)
        // A named bus is attenuated by the bridge, not twice by its process tap.
        let gain = isMuted(groupName) && destination != "bus" ? 0 :
            (destination == "bus" ? 1 : level(for: groupName)) * appLevel(for: key)
        let target: String?
        switch destination {
        case "bus":
            target = availableBusUIDs[groupName]
        case "scarlett":
            target = selectedScarlettUID
        default:
            target = nil
        }

        if gain >= 0.9999 && target == nil {
            router.reset(key: key)
            return
        }

        // This is an actual app-to-hardware route via Core Audio process taps.
        // It does not create a persistent virtual driver or change the Mac default.
        router.setOutputDevice(target, forKey: key)
        router.setVolume(Float(gain), forKey: key)
        router.setMuted(gain == 0, forKey: key)
    }

    func importSound(_ url: URL, index: Int) {
        guard pads.indices.contains(index) else { return }
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let folder = Self.supportFolder.appendingPathComponent("Sounds", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder,
                                                     withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(
                UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: destination)
            pads[index].filePath = destination.path
            pads[index].label = String(url.deletingPathExtension().lastPathComponent.prefix(18))
            persist()
            message = "Saved sound: " + pads[index].label
        } catch {
            message = "Could not import: " + error.localizedDescription
        }
    }

    func playSound(_ index: Int) {
        guard pads.indices.contains(index),
              let path = pads[index].filePath,
              let sound = NSSound(contentsOfFile: path, byReference: true)
        else {
            message = "Add a sound file to this button first."
            return
        }
        sound.volume = Float(isMuted("Sounds") ? 0 : level(for: "Sounds"))
        playing.removeAll { !$0.isPlaying }
        playing.append(sound)
        if !sound.play() { message = "Sound playback failed." }
    }

    func saveScene(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty && name.count <= 64 else {
            message = "Enter a scene name up to 64 characters."
            return
        }
        let scene = StudioScene(
            id: UUID(), name: name, createdAt: Date(), groups: groups,
            assignments: assignments, groupLevels: groupLevels,
            appLevels: appLevels, muted: muted, groupOutputs: groupOutputs
        )
        scenes.insert(scene, at: 0)
        persistScenes()
        message = "Saved scene: " + name
    }

    func loadScene(_ id: UUID, router: RouterManager) {
        guard let scene = scenes.first(where: { $0.id == id }) else { return }
        groups = scene.groups
        assignments = scene.assignments
        groupLevels = scene.groupLevels
        appLevels = scene.appLevels
        muted = scene.muted
        groupOutputs = scene.groupOutputs
        for app in router.apps { apply(app.key, router: router) }
        persist()
        message = "Loaded scene: " + scene.name
    }

    func deleteScene(_ id: UUID) {
        guard let scene = scenes.first(where: { $0.id == id }) else { return }
        scenes.removeAll { $0.id == id }
        persistScenes()
        message = "Deleted scene: " + scene.name
    }

    private func persistScenes() {
        guard let data = try? JSONEncoder().encode(scenes) else { return }
        try? data.write(to: Self.scenesURL, options: .atomic)
    }

    func resetMix(router: RouterManager) {
        groupLevels = [:]
        appLevels = [:]
        muted = []
        for app in router.apps { router.reset(key: app.key) }
        persist()
        message = "Mixer reset. Mac audio remains unchanged."
    }

    func startController(router: RouterManager) {
        guard localControl == nil else { return }
        let api = LocalControl(studio: self, router: router)
        do {
            try api.start()
            localControl = api
        } catch {
            message = "Controller integration unavailable."
        }
    }

    private func persist() {
        let s = SimpleMixerSettings(groups: groups, assignments: assignments,
                                    groupLevels: groupLevels, appLevels: appLevels,
                                    muted: muted, pads: pads,
                                    groupOutputs: groupOutputs)
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: Self.settingsURL, options: .atomic)
        }
    }
}
