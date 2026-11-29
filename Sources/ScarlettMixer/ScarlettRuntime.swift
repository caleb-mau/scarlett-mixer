import AudioRouterCore
import Foundation

/// Keeps audio HAL discovery and routing lifecycle outside the first
/// SwiftUI window construction. The window must appear even if a third-party
/// Core Audio driver hangs while responding to a property query.
@MainActor
final class ScarlettRuntime: ObservableObject {
    private var timer: Timer?

    func start(router: RouterManager, mixer: StudioModel,
               hardware: ScarlettHardware, endpoints: ScarlettEndpoints,
               bridge: ScarlettBusBridge, usb: ScarlettUSBControl) {
        guard timer == nil else { return }
        mixer.startController(router: router)
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            Task { @MainActor in
                self.tick(router: router, mixer: mixer,
                          hardware: hardware, endpoints: endpoints, bridge: bridge, usb: usb)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.tick(router: router, mixer: mixer,
                      hardware: hardware, endpoints: endpoints, bridge: bridge, usb: usb)
        }
    }

    private func tick(router: RouterManager, mixer: StudioModel,
                      hardware: ScarlettHardware, endpoints: ScarlettEndpoints,
                      bridge: ScarlettBusBridge, usb: ScarlettUSBControl) {
        let connectedBefore = hardware.isConnected
        hardware.refresh()
        usb.refresh(hardware.selectedDevice)
        endpoints.refresh()
        mixer.updateBuses(endpoints.available, router: router)
        mixer.useScarlett(hardware.physicalUID, router: router)
        mixer.refreshKnownApps(router.apps, router: router)
        bridge.updateGains(groups: mixer.groups,
                           levels: mixer.groupLevels, muted: mixer.muted)
        bridge.refresh(device: hardware.selectedDevice,
                       endpoints: endpoints.available.count)
        hardware.pollMeter()
        if !connectedBefore && hardware.isConnected {
            mixer.restore(router: router)
        } else if connectedBefore && !hardware.isConnected {
            mixer.disconnect(router: router)
        }
    }
}
