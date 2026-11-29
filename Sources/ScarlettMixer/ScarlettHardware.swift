import AudioRouterCore
import CoreAudio
import Foundation
import IOKit

/// Physical Focusrite hardware. This model records what the Mac can actually see.
/// It never opens a vendor USB endpoint or changes power, gain, or monitoring.
struct ScarlettDevice: Identifiable, Hashable, Sendable {
    enum ControlProtocol: String, Sendable {
        case scarlett2 = "Scarlett2"
        case fcp = "Focusrite Control Protocol"
        case legacy = "Legacy"
        case genericUSB = "USB Audio"

        var caption: String {
            switch self {
            case .scarlett2: "Linux Scarlett2 hardware-control protocol"
            case .fcp: "Linux FCP hardware-control protocol"
            case .legacy: "Legacy Scarlett hardware controls"
            case .genericUSB: "Standard USB audio; control mapping unverified"
            }
        }
    }

    let id: String
    let name: String
    let serial: String
    let productID: Int
    let firmwareBCD: Int
    let inputChannels: Int
    let outputChannels: Int
    let audioUID: String?
    let controlProtocol: ControlProtocol
    let sampleRate: Double

    var isAudioReady: Bool { audioUID != nil }
    var playbackPairs: Int { outputChannels / 2 }
    var sampleRateDescription: String {
        if sampleRate <= 0 { return "Unknown rate" }
        return "\(Int(sampleRate / 1000)) kHz"
    }
}

/// Models and features are discovered, not assumed. New Scarletts can appear as USB
/// audio devices before their proprietary hardware-control mapping is known.
@MainActor
final class ScarlettHardware: ObservableObject {
    @Published private(set) var devices: [ScarlettDevice] = []
    @Published var selectedDeviceID: String?
    @Published private(set) var meterLeft: Float = 0
    @Published private(set) var meterRight: Float = 0
    @Published private(set) var meterError: String?

    private var meter: InputMonitor?
    private var meterUID: String?
    private var meterStartingUID: String?
    private let vendorID = 0x1235

    var selectedDevice: ScarlettDevice? {
        devices.first { $0.id == selectedDeviceID } ?? devices.first
    }
    var isConnected: Bool { selectedDevice?.isAudioReady == true }
    var deviceName: String { selectedDevice?.name ?? "No Scarlett connected" }
    var inputChannels: Int { selectedDevice?.inputChannels ?? 0 }
    var outputChannels: Int { selectedDevice?.outputChannels ?? 0 }
    var sampleRateDescription: String {
        selectedDevice?.sampleRateDescription ?? "Not connected"
    }
    var physicalUID: String? { selectedDevice?.audioUID }

    func select(_ device: ScarlettDevice) {
        selectedDeviceID = device.id
        // Meter recording is opt-in from Inputs, never started in app startup.
    }

    func refresh() {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IOUSBHostDevice"),
            &iterator
        ) == KERN_SUCCESS else {
            devices = []
            return
        }
        defer { IOObjectRelease(iterator) }

        let audio = AudioDevices.named("Scarlett").filter {
            $0.transportKind == .usb &&
            ($0.manufacturer.localizedCaseInsensitiveContains("Focusrite") ||
             $0.name.localizedCaseInsensitiveContains("Scarlett"))
        }
        var matchedUIDs: Set<String> = []
        var discovered: [ScarlettDevice] = []

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard number(service, "idVendor") == vendorID,
                  let productID = number(service, "idProduct"),
                  let name = string(service, "USB Product Name"),
                  name.localizedCaseInsensitiveContains("Scarlett") else {
                continue
            }

            let serial = string(service, "USB Serial Number") ?? ""
            let audioDevice = audio.first {
                !matchedUIDs.contains($0.uid) &&
                (!serial.isEmpty && $0.uid.localizedCaseInsensitiveContains(serial))
            } ?? audio.first {
                !matchedUIDs.contains($0.uid) &&
                ($0.name.localizedCaseInsensitiveContains(name) ||
                 name.localizedCaseInsensitiveContains($0.name))
            }

            if let audioDevice { matchedUIDs.insert(audioDevice.uid) }
            let id = serial.isEmpty
                ? String(format: "%04x-%04x", vendorID, productID)
                : "\(productID)-\(serial)"

            let rate = audioDevice.map { nominalSampleRate($0.id) } ?? 0
            discovered.append(ScarlettDevice(
                id: id, name: audioDevice?.name ?? name, serial: serial,
                productID: productID, firmwareBCD: number(service, "bcdDevice") ?? 0,
                inputChannels: audioDevice?.inputChannels ?? 0,
                outputChannels: audioDevice?.outputChannels ?? 0,
                audioUID: audioDevice?.uid,
                controlProtocol: protocolFor(productID: productID),
                sampleRate: rate
            ))
        }
        devices = discovered.sorted { $0.name < $1.name }
        if let id = selectedDeviceID, devices.contains(where: { $0.id == id }) {
            // Keep user selection.
        } else {
            selectedDeviceID = devices.first?.id
        }
        // Avoid creating Core Audio IOProcs during the main window's launch.
    }

    func pollMeter() {
        if let meter {
            let levels = meter.currentLevels
            meterLeft = levels.left
            meterRight = levels.right
        }
    }

    func startMeters() {
        guard let uid = physicalUID, inputChannels > 0 else { return }
        guard meterUID != uid, meterStartingUID != uid else { return }
        meterStartingUID = uid
        meterError = "Connecting to Scarlett input metering…"
        Task.detached(priority: .utility) {
            let monitor = InputMonitor(deviceUID: uid)
            do {
                try monitor.start()
                await MainActor.run {
                    guard self.physicalUID == uid else {
                        Task.detached { monitor.stop() }
                        return
                    }
                    if let old = self.meter { Task.detached { old.stop() } }
                    self.meter = monitor
                    self.meterUID = uid
                    self.meterStartingUID = nil
                    self.meterError = nil
                }
            } catch {
                await MainActor.run {
                    self.meterStartingUID = nil
                    self.meterError = "Audio input metering unavailable: " +
                        error.localizedDescription
                }
            }
        }
    }

    private func protocolFor(productID: Int) -> ScarlettDevice.ControlProtocol {
        switch productID {
        case 0x8201, 0x8203, 0x8204,
             0x8210...0x8215, 0x8218...0x821a:
            return .scarlett2
        case 0x821b...0x821d: return .fcp
        case 0x8200...0x8209: return .legacy
        default: return .genericUSB
        }
    }

    private func nominalSampleRate(_ device: AudioObjectID) -> Double {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var sampleRate: Double = 0
        var size = UInt32(MemoryLayout<Double>.size)
        let err = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &sampleRate)
        return err == noErr ? sampleRate : 0
    }

    private func number(_ service: io_registry_entry_t, _ name: String) -> Int? {
        guard let property = IORegistryEntryCreateCFProperty(
            service, name as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? NSNumber else { return nil }
        return property.intValue
    }

    private func string(_ service: io_registry_entry_t, _ name: String) -> String? {
        IORegistryEntryCreateCFProperty(
            service, name as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? String
    }
}
