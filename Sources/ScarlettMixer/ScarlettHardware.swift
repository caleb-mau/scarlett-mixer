import AudioRouterCore
import Foundation
import IOKit

/// Discovers the real USB Scarlett signature without claiming the USB interface.
/// This does not issue vendor USB writes or change existing Focusrite settings.
@MainActor
final class ScarlettHardware: ObservableObject {
    @Published private(set) var isConnected = false
    @Published private(set) var deviceName = "Scarlett Solo 4th Gen"
    @Published private(set) var inputChannels = 0
    @Published private(set) var outputChannels = 0
    @Published private(set) var sampleRateDescription = "48 kHz"
    @Published private(set) var physicalUID: String?

    // Focusrite USB VID 0x1235, Scarlett Solo fourth-generation PID 0x8218.
    private let vendorID = 0x1235
    private let productID = 0x8218

    func refresh() {
        var iterator: io_iterator_t = 0
        let matching = IOServiceMatching("IOUSBHostDevice")
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            setDisconnected()
            return
        }
        defer { IOObjectRelease(iterator) }

        var found = false
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let vendor = number(service, "idVendor"),
                  let product = number(service, "idProduct"),
                  vendor == vendorID, product == productID else { continue }
            found = true
            break
        }

        guard found,
              let audioDevice = AudioDevices.all().first(where: {
                  $0.transportKind == .usb &&
                  $0.manufacturer.localizedCaseInsensitiveContains("Focusrite") &&
                  $0.name.localizedCaseInsensitiveContains("Scarlett Solo 4th Gen") &&
                  $0.uid.contains("Focusrite")
              })
        else {
            setDisconnected()
            return
        }

        isConnected = true
        physicalUID = audioDevice.uid
        deviceName = audioDevice.name
        inputChannels = audioDevice.inputChannels
        outputChannels = audioDevice.outputChannels
    }

    private func number(_ service: io_registry_entry_t, _ name: String) -> Int? {
        guard let property = IORegistryEntryCreateCFProperty(service,
                                                              name as CFString,
                                                              kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber else { return nil }
        return property.intValue
    }

    private func setDisconnected() {
        isConnected = false
        physicalUID = nil
        inputChannels = 0
        outputChannels = 0
    }
}
