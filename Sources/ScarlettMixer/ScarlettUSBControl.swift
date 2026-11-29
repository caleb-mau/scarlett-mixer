import Foundation
import SwiftUI

/// Persistent Scarlett2 USB control session. The helper claims the native USB
/// interface once and keeps it open, rather than reinitializing libusb for
/// every UI refresh. A failed/disconnected process reconnects with backoff.
@MainActor
final class ScarlettUSBControl: ObservableObject {
    @Published private(set) var values: [String: Int] = [:]
    @Published private(set) var firmware: Int?
    @Published private(set) var isBusy = false
    @Published private(set) var message = "Connect a Scarlett to use hardware controls."
    @Published private(set) var lastRead: Date?

    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var deviceID: String?
    private var currentBuffer = Data()
    private var pendingValues: [String: Int] = [:]
    private var pendingFirmware: Int?
    private var pendingVerification: String?
    private var pendingError: String?
    private var lastPoll: Date = .distantPast
    private var lastAttempt: Date = .distantPast

    var supported: Bool { process?.isRunning == true && firmware != nil && !values.isEmpty }
    var directMonitor: Int? { values["direct_monitor"] }
    var instrumentMode: Int? { values["instrument_mode"] }
    var airMode: Int? { values["air_mode"] }
    var phantomPower: Int? { values["phantom_48v"] }

    /// Safe to call frequently: no extra USB claim or handshake while running.
    func refresh(_ device: ScarlettDevice?) {
        guard let device, device.productID == 0x8218,
              device.isAudioReady else {
            stop()
            message = device == nil ? "No Scarlett connected."
                : "USB hardware controls are not mapped for this Scarlett yet."
            return
        }
        if process?.isRunning == true && deviceID == device.id {
            if Date().timeIntervalSince(lastPoll) >= 5 && !isBusy {
                sendCommand("refresh")
            }
            return
        }
        guard Date().timeIntervalSince(lastAttempt) >= 5 else { return }
        if process?.isRunning == true { stop() }
        start(device)
    }

    func set(_ control: String, value: Int, device: ScarlettDevice?) {
        guard let device, device.id == deviceID, supported, !isBusy else { return }
        let ranges: [String: ClosedRange<Int>] = [
            "direct_monitor": 0...2,
            "instrument_mode": 0...1,
            "air_mode": 0...2,
            "phantom_48v": 0...1
        ]
        guard ranges[control]?.contains(value) == true else {
            message = "Unsupported hardware control value."
            return
        }
        if values[control] == value { return }
        sendCommand("set " + control + "=" + String(value))
    }

    private func start(_ device: ScarlettDevice) {
        let helper = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Helpers/scarlett2_probe")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            message = "Scarlett USB controller is missing."
            return
        }
        lastAttempt = Date()
        let p = Process()
        p.executableURL = helper
        p.arguments = ["--session", String(format: "0x%04X", device.productID)]
        let input = Pipe()
        let output = Pipe()
        p.standardInput = input
        p.standardOutput = output
        let log = StudioModel.supportFolder.appendingPathComponent("usb-control.log")
        if !FileManager.default.fileExists(atPath: log.path) {
            FileManager.default.createFile(atPath: log.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: log) {
            try? handle.seekToEnd()
            p.standardError = handle
        }
        process = p
        deviceID = device.id
        stdinHandle = input.fileHandleForWriting
        stdoutHandle = output.fileHandleForReading
        pendingValues = [:]
        values = [:]
        firmware = nil
        pendingFirmware = nil
        pendingError = nil
        currentBuffer = Data()
        lastPoll = Date()
        message = "Connecting to Scarlett USB…"
        isBusy = true

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor [weak self] in
                self?.consume(data)
            }
        }

        p.terminationHandler = { [weak self] ended in
            Task { @MainActor [weak self] in
                guard let self, self.process === ended else { return }
                self.detach()
                self.message = "Scarlett USB disconnected. Retrying when available."
            }
        }
        do {
            try p.run()
        } catch {
            detach()
            message = "Could not establish Scarlett USB connection."
        }
    }

    private func consume(_ bytes: Data) {
        currentBuffer.append(bytes)
        // Reject unbounded or malformed output from a child process.
        if currentBuffer.count > 32_768 {
            pendingError = "USB controller returned too much data."
            currentBuffer.removeAll()
            isBusy = false
            return
        }
        while let index = currentBuffer.firstIndex(of: 10) {
            let line = String(decoding: currentBuffer.prefix(upTo: index), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            currentBuffer.removeSubrange(...index)
            if line == "END" {
                if let error = pendingError {
                    message = error
                    pendingError = nil
                } else {
                    for (name, value) in pendingValues { values[name] = value }
                    if let fw = pendingFirmware { firmware = fw }
                    lastRead = Date()
                    message = pendingVerification == nil
                        ? "Scarlett USB connected (persistent session)"
                        : "Hardware change verified: " + pendingVerification!
                }
                pendingValues.removeAll()
                pendingVerification = nil
                pendingFirmware = nil
                isBusy = false
                continue
            }
            if line.hasPrefix("ERROR ") {
                pendingError = line
                continue
            }
            let fields = line.split(separator: "=", maxSplits: 1)
            guard fields.count == 2, let value = Int(fields[1].split(separator: " ")[0]) else {
                continue
            }
            if fields[0] == "firmware" {
                pendingFirmware = value
            } else if fields[0].hasPrefix("verified_") {
                pendingVerification = String(fields[0].dropFirst("verified_".count)) + "=" + String(value)
            } else {
                pendingValues[String(fields[0])] = value
            }
        }
    }

    private func sendCommand(_ command: String) {
        guard let process, process.isRunning, let stdinHandle else { return }
        isBusy = true
        lastPoll = Date()
        pendingValues.removeAll()
        pendingVerification = nil
        pendingError = nil
        do {
            try stdinHandle.write(contentsOf: Data((command + "\n").utf8))
        } catch {
            message = "Scarlett USB session was lost."
            stop()
        }
    }

    private func detach() {
        stdoutHandle?.readabilityHandler = nil
        stdoutHandle = nil
        stdinHandle = nil
        process = nil
        deviceID = nil
        firmware = nil
        values = [:]
        pendingValues = [:]
        currentBuffer = Data()
        isBusy = false
    }

    private func stop() {
        if let p = process, p.isRunning {
            // Releasing the USB interface is handled by the child's cleanup.
            try? stdinHandle?.write(contentsOf: Data("quit\n".utf8))
            p.terminate()
        }
        detach()
    }
}
