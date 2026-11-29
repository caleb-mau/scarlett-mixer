import AppKit
import AudioRouterCore
import Foundation
import SwiftUI

struct SoundPad: Identifiable, Codable {
    var id = UUID()
    var label: String
    var filePath: String?
}

private struct SimpleMixerSettings: Codable {
    var groups: [String]
    var assignments: [String: String]
    var groupLevels: [String: Double]
    var appLevels: [String: Double]
    var muted: Set<String>
    var pads: [SoundPad]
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
        }
    }

    var appGroups: [String] { groups.filter { $0 != "Sounds" } }
    func group(for key: String) -> String { assignments[key] ?? "System" }
    func level(for group: String) -> Double { groupLevels[group] ?? 1 }
    func appLevel(for key: String) -> Double { appLevels[key] ?? 1 }
    func isMuted(_ group: String) -> Bool { muted.contains(group) }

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
        let gain = isMuted(groupName) ? 0 : level(for: groupName) * appLevel(for: key)

        if gain >= 0.9999 {
            router.reset(key: key)
            return
        }

        // Do not change the user's system default playback device or create
        // named HAL drivers. Route this process through the current output.
        router.setOutputDevice(nil, forKey: key)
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
                                    muted: muted, pads: pads)
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: Self.settingsURL, options: .atomic)
        }
    }
}
