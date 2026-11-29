import Foundation
import SwiftUI

/// Native Scarlett2 hardware-control client; the transport is a standalone
/// libusb helper bundled in the app. Only Solo 4th Gen writes are supported.
@MainActor
final class ScarlettUSBControl: ObservableObject {
    @Published private(set) var values: [String: Int] = [:]
    @Published private(set) var firmware: Int?
    @Published private(set) var isBusy = false
    @Published private(set) var message = "Reading hardware settings…"
    @Published private(set) var lastRead: Date?

    private var lastDeviceID: String?

    var supported: Bool { firmware != nil && !values.isEmpty }
    var directMonitor: Int? { values["direct_monitor"] }
    var instrumentMode: Int? { values["instrument_mode"] }
    var airMode: Int? { values["air_mode"] }
    var phantomPower: Int? { values["phantom_48v"] }

    func refresh(_ device: ScarlettDevice?) {
        guard let device, device.productID == 0x8218,
              device.isAudioReady else {
            values = [:]
            firmware = nil
            message = "Hardware controls are not mapped for this model yet."
            return
        }
        guard !isBusy else { return }
        if lastDeviceID != device.id {
            values = [:]
            firmware = nil
            lastDeviceID = device.id
        }
        run(device: device, change: nil)
    }

    func set(_ control: String, value: Int, device: ScarlettDevice?) {
        guard let device, device.productID == 0x8218,
              supported, !isBusy else { return }
        let ranges: [String: ClosedRange<Int>] = [
            "direct_monitor": 0...2,
            "instrument_mode": 0...1,
            "air_mode": 0...2,
            "phantom_48v": 0...1
        ]
        guard ranges[control]?.contains(value) == true else {
            message = "Unsupported control value."
            return
        }
        guard values[control] != value else { return }
        run(device: device, change: "\(control)=\(value)")
    }

    private func run(device: ScarlettDevice, change: String?) {
        let helper = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Helpers/scarlett2_probe").path
        guard FileManager.default.isExecutableFile(atPath: helper) else {
            message = "Scarlett USB helper is not bundled."
            return
        }
        isBusy = true
        let args = [String(format: "0x%04X", device.productID)] +
            (change.map { ["--set", $0] } ?? [])
        Task.detached(priority: .utility) {
            let output = Self.invoke(helper, arguments: args)
            await MainActor.run {
                self.isBusy = false
                guard self.lastDeviceID == nil ||
                      self.lastDeviceID == device.id else {
                    return
                }
                if let output {
                    var read: [String: Int] = [:]
                    var version: Int?
                    for line in output.split(whereSeparator: \.isNewline) {
                        let components = line.split(separator: "=", maxSplits: 1)
                        guard components.count == 2,
                              let value = Int(components[1]) else { continue }
                        if components[0] == "firmware" { version = value }
                        else { read[String(components[0])] = value }
                    }
                    self.firmware = version
                    for (name, value) in read where !name.hasPrefix("verified_") {
                        self.values[name] = value
                    }
                    self.lastDeviceID = device.id
                    self.lastRead = Date()
                    self.message = change == nil ? "Live USB controls connected"
                        : "Hardware change verified: \(change!)"
                } else {
                    self.message = "USB hardware query failed. Another application may be using the Scarlett control interface."
                }
            }
        }
    }

    private nonisolated static func invoke(_ executable: String,
                                            arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(decoding: data, as: UTF8.self)
        } catch {
            return nil
        }
    }
}
