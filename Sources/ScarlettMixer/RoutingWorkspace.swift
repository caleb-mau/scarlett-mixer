import AudioRouterCore
import CoreAudio
import Foundation
import SwiftUI

/// This panel intentionally distinguishes active Core Audio routes from
/// outputs requiring a software bus or model-specific hardware mixer support.
struct RoutingWorkspace: View {
    @EnvironmentObject private var endpoints: ScarlettEndpoints
    @EnvironmentObject private var router: RouterManager
    @EnvironmentObject private var mixer: StudioModel
    @EnvironmentObject private var hardware: ScarlettHardware

    private var sources: [String] { mixer.appGroups }

    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ROUTING")
                        .font(.system(size: 17, weight: .bold))
                    Text("Choose where each app mix is heard. Routes apply live.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Label("LIVE", systemImage: "circle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.green)
            }

            ScrollView(.horizontal) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow {
                        Text("DESTINATION  /  SOURCE")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 181, alignment: .leading)
                        ForEach(sources, id: \.self) { source in
                            Text(source.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .frame(width: 92)
                        }
                    }
                    .padding(.vertical, 15)

                    routeRow("Mac default", key: "system",
                             detail: "Whatever output macOS already uses")
                    routeRow(hardware.isConnected
                             ? "Scarlett output 1-2" : "Scarlett disconnected",
                             key: "scarlett",
                             detail: "Physical Scarlett stereo output")
                    routeRow("Named Scarlett buses",
                             key: "bus",
                             detail: "Each source gets its own selectable (Scarlett) audio device")
                }
                .padding(15)
                .background(Color.white.opacity(0.055),
                            in: RoundedRectangle(cornerRadius: 11))
            }
            .scrollIndicators(.visible)

            HStack(spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                Text("Choose the Named Scarlett buses row to send a mix to its own selectable audio device. " +
                     "The bridge mixes installed buses into your physical Scarlett. " +
                     "Independent secondary recording sends and network transports are still in development.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 11) {
                Text("OUTPUT CAPABILITIES")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.2)

                capability("Scarlett hardware stereo",
                           detail: "Applications can route directly to the selected interface",
                           active: hardware.isConnected, supported: true)
                capability("Additional hardware output pairs",
                           detail: "Found: \(max(0, (hardware.outputChannels - 2) / 2)) stereo pairs. Independent channel-pair routing is not yet implemented.",
                           active: false, supported: false)
                capability("OBS and recording",
                           detail: "Named Scarlett buses are selectable as OBS audio inputs",
                           active: !endpoints.available.isEmpty, supported: true)
                capability("Chat microphone bus",
                           detail: "Separate chat-only capture bus not yet implemented",
                           active: false, supported: false)
                capability("Network audio sends",
                           detail: "RTP/AES67 audio transport not yet implemented",
                           active: false, supported: false)
            }
            .padding(19)
            .background(Color.white.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: 11))

            Text("Source assignments")
                .font(.system(size: 14, weight: .semibold))
            Text("Move an application into Game, Chat, Music or another mix from the Mixer panel. Each column here controls that entire group.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(26)
    }

    private func routeRow(_ name: String, key: String, detail: String) -> some View {
        GridRow {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(width: 181, height: 65, alignment: .leading)

            ForEach(sources, id: \.self) { source in
                Button {
                    mixer.setOutput(key, for: source, router: router)
                } label: {
                    Image(systemName: mixer.output(for: source) == key
                          ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(mixer.output(for: source) == key
                                         ? Color(red: 0.97, green: 0.32, blue: 0.38)
                                         : Color.white.opacity(0.25))
                        .frame(width: 92, height: 65)
                        .background(Color.black.opacity(0.13))
                }
                .buttonStyle(.plain)
                .disabled((key == "scarlett" && !hardware.isConnected) ||
                          (key == "bus" && !endpoints.isAvailable(source)))
                .help("Send \(source) to \(name)")
            }
        }
    }

    private func capability(_ title: String, detail: String,
                            active: Bool, supported: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: active ? "checkmark.circle.fill" :
                    supported ? "cable.connector" : "circle.dotted")
                .foregroundStyle(active ? .green : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(active ? "Ready" : supported ? "No device" : "Not available")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 5)
    }
}

struct ScarlettInputWorkspace: View {
    @EnvironmentObject private var hardware: ScarlettHardware
    @EnvironmentObject private var usb: ScarlettUSBControl
    @State private var phantomChoice: Int?
    @State private var showPhantomConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("INPUTS")
                        .font(.system(size: 17, weight: .bold))
                    Text("Live audio input metering from your Scarlett.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(hardware.sampleRateDescription)
                    .font(.system(size: 12, weight: .medium))
                    .padding(8)
                    .background(Color.white.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 7))
            }
            if hardware.isConnected {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(0..<min(hardware.inputChannels, 2), id: \.self) { i in
                        InputStrip(
                            title: hardware.deviceName.localizedCaseInsensitiveContains("Solo")
                                   ? "Analogue \(i + 1)" : "Input \(i + 1)",
                            value: i == 0 ? hardware.meterLeft : hardware.meterRight
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hardware.inputChannels > 2 {
                    Label("\(hardware.inputChannels - 2) additional USB input channels are exposed to recording apps. Multi-channel metering is in development.", systemImage: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                if let issue = hardware.meterError {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            } else {
                ContentUnavailableView(
                    "No Scarlett connected",
                    systemImage: "cable.connector.slash",
                    description: Text("Connect a Scarlett over USB to display its inputs.")
                )
            }

            Divider()
            Text("HARDWARE CONTROLS")
                .font(.system(size: 12, weight: .bold))
            if let device = hardware.selectedDevice, device.productID == 0x8218 {
                if usb.supported {
                    Group {
                        LabeledContent("Direct monitoring") {
                            Picker("Direct monitoring", selection: Binding(
                                get: { usb.directMonitor ?? 0 },
                                set: { usb.set("direct_monitor", value: $0,
                                               device: hardware.selectedDevice) }
                            )) {
                                Text("Off").tag(0)
                                Text("Mono").tag(1)
                                Text("Stereo").tag(2)
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                        LabeledContent("Input 1 (Instrument)") {
                            Toggle("Instrument", isOn: Binding(
                                get: { usb.instrumentMode == 1 },
                                set: { usb.set("instrument_mode", value: $0 ? 1 : 0,
                                               device: hardware.selectedDevice) }
                            ))
                            .labelsHidden()
                        }
                        LabeledContent("Input 2 (Air)") {
                            Picker("Air", selection: Binding(
                                get: { usb.airMode ?? 0 },
                                set: { usb.set("air_mode", value: $0,
                                               device: hardware.selectedDevice) }
                            )) {
                                Text("Off").tag(0)
                                Text("Presence").tag(1)
                                Text("Presence + Drive").tag(2)
                            }
                            .labelsHidden()
                            .frame(width: 185)
                        }
                        LabeledContent("Input 2 (+48 V)") {
                            Toggle("Phantom power", isOn: Binding(
                                get: { usb.phantomPower == 1 },
                                set: {
                                    phantomChoice = $0 ? 1 : 0
                                    showPhantomConfirm = true
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                    .font(.system(size: 12))
                    .disabled(usb.isBusy)
                } else {
                    ProgressView("Connecting to Scarlett USB controls…")
                        .font(.system(size: 11))
                }
            } else {
                Text("This Scarlett's hardware-control mapping is not yet integrated. Standard audio inputs and application routing remain available.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Text(usb.message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("Refresh Hardware Controls") {
                usb.refresh(hardware.selectedDevice)
            }
            .buttonStyle(.bordered)
        }
        .padding(26)
        .task {
            usb.refresh(hardware.selectedDevice)
            hardware.startMeters()
        }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            usb.refresh(hardware.selectedDevice)
        }
        .confirmationDialog("Change +48 V phantom power?",
                            isPresented: $showPhantomConfirm) {
            Button(phantomChoice == 1 ? "Enable +48 V" : "Disable +48 V") {
                if let choice = phantomChoice {
                    usb.set("phantom_48v", value: choice,
                            device: hardware.selectedDevice)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Phantom power affects the physical microphone input. Only enable it for a microphone designed to use it. Lower the monitoring volume first.")
        }
    }
}

private struct InputStrip: View {
    let title: String
    let value: Float

    var body: some View {
        VStack(spacing: 11) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black.opacity(0.4))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(value > 0.92 ? .red : .green)
                        .frame(height: max(2, geo.size.height * CGFloat(
                            min(1, max(0, value))
                        )))
                }
            }
            .frame(width: 35, height: 236)
            Text(value < 0.0001
                 ? "-∞ dB" : String(format: "%.1f dB", 20 * log10(Double(value))))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .frame(width: 118)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 9))
    }
}

struct ScarlettNetworkWorkspace: View {
    @EnvironmentObject private var hardware: ScarlettHardware

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("NETWORK & CONTROL")
                .font(.system(size: 17, weight: .bold))
            Text("Control is available today. Network audio needs a separate transport, clocking and security layer.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 9) {
                Label("Local Stream Deck control", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.green)
                Text("The mixer exposes an HTTP control API on localhost only. Automate faders, mutes and soundboard pads with local Stream Deck scripts.")
                    .font(.system(size: 12))
                VStack(alignment: .leading, spacing: 6) {
                Text("GET /health")
                Text("POST /channel/game/volume?value=0.5")
                Text("POST /route/game?destination=scarlett")
                Text("POST /scene/name?name=Sunday%20Service")
                Text("POST /pad/0")
            }
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 10))

            Text("LARGER INSTALLATIONS")
                .font(.system(size: 12, weight: .bold))
            Label("Multiple connected Scarletts can be discovered and selected.", systemImage: "checkmark")
                .font(.system(size: 12))
            Label("Audio over LAN (church campuses, remote booths, intercoms) is not implemented yet.", systemImage: "network")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Label("No network audio is transmitted without explicit setup.", systemImage: "lock.shield")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(26)
    }
}

struct ScarlettSettingsWorkspace: View {
    @EnvironmentObject private var hardware: ScarlettHardware
    @State private var pluginMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            Text("DEVICE SETTINGS")
                .font(.system(size: 17, weight: .bold))
            VStack(alignment: .leading, spacing: 9) {
                Text("STREAM DECK")
                    .font(.system(size: 12, weight: .bold))
                Text("Use Stream Deck keys and dials for faders, mutes, sound pads, saved scenes and routing.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Button {
                    let plugin = Bundle.main.resourceURL?
                        .appendingPathComponent("Scarlett-Mixer.streamDeckPlugin")
                    if let plugin, FileManager.default.fileExists(atPath: plugin.path) {
                        NSWorkspace.shared.open(plugin)
                        pluginMessage = "Opening the Stream Deck plugin installer."
                    } else {
                        pluginMessage = "Plugin unavailable. Install it from the release."
                    }
                } label: {
                    Label("Install Stream Deck Plugin", systemImage: "square.grid.3x3")
                }
                .buttonStyle(.borderedProminent)
                if !pluginMessage.isEmpty {
                    Text(pluginMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(15)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            Divider()
            if let device = hardware.selectedDevice {
                LabeledContent("Name", value: device.name)
                LabeledContent("USB product", value: String(format: "0x%04X", device.productID))
                LabeledContent("Protocol", value: device.controlProtocol.rawValue)
                LabeledContent("Input channels", value: String(device.inputChannels))
                LabeledContent("Output channels", value: String(device.outputChannels))
                LabeledContent("Sample rate", value: device.sampleRateDescription)
                Divider()
                Text(device.controlProtocol.caption)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("Scarlett hardware-control protocol support is being implemented model by model. The current version does not modify phantom power, gain, Air, or routing stored inside the interface.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                ContentUnavailableView("No Scarlett connected",
                                       systemImage: "cable.connector")
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScarlettScenesWorkspace: View {
    @EnvironmentObject private var mixer: StudioModel
    @EnvironmentObject private var router: RouterManager
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 23) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SCENES & PRESETS")
                    .font(.system(size: 17, weight: .bold))
                Text("Save a complete audio setup and recall it for gaming, streaming, worship services or recordings.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                TextField("Scene name, e.g. Sunday Service", text: $name)
                    .textFieldStyle(.roundedBorder)
                Button("Save Current Mix") {
                    mixer.saveScene(named: name)
                    name = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            VStack(alignment: .leading, spacing: 8) {
                if mixer.scenes.isEmpty {
                    ContentUnavailableView("No saved scenes",
                        systemImage: "square.stack.3d.up",
                        description: Text("Set your faders and routes, then save a scene."))
                }
                ForEach(mixer.scenes) { scene in
                    HStack(spacing: 12) {
                        Image(systemName: "slider.vertical.3")
                            .foregroundStyle(.red)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(scene.name)
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(scene.groups.count) mixes • \(scene.assignments.count) assigned apps")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Load") { mixer.loadScene(scene.id, router: router) }
                            .buttonStyle(.borderedProminent)
                        Button(role: .destructive) {
                            mixer.deleteScene(scene.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 9))
                }
            }
            Divider()
            Label("Scenes save software faders, mutes, group assignments and routes. They do not modify hardware phantom power, instrument mode, Air or gain.", systemImage: "lock.shield")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A real selectable stereo Core Audio driver is generated for each named mix.
/// Installing the HAL driver requires explicit macOS Installer authorization.
struct ScarlettDevicesWorkspace: View {
    @EnvironmentObject private var mixer: StudioModel
    @EnvironmentObject private var endpoints: ScarlettEndpoints
    @EnvironmentObject private var bridge: ScarlettBusBridge
    @EnvironmentObject private var hardware: ScarlettHardware

    private var busNames: [String] {
        mixer.groups + (mixer.groups.contains("Mic") ? [] : ["Mic"])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("AUDIO DEVICES")
                        .font(.system(size: 17, weight: .bold))
                    Text("Each mix becomes a selectable stereo device in macOS, games, OBS, and recording apps.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    endpoints.openAudioSetup()
                } label: {
                    Label("Manage Audio Devices", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!endpoints.building.isEmpty)
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(busNames, id: \.self) { name in
                    HStack(spacing: 13) {
                        Image(systemName: name == "Mic" ? "mic.fill" : "waveform")
                            .foregroundStyle(Color(red: 0.96, green: 0.29, blue: 0.35))
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("(Scarlett) " + name)
                                .font(.system(size: 13, weight: .semibold))
                            Text(endpoints.isAvailable(name)
                                 ? "Selectable as input and output in audio applications"
                                 : endpoints.isInstalled(name)
                                   ? "Installed, but macOS has not loaded this named device"
                                   : "Not installed")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if endpoints.isAvailable(name) {
                            Label("Active", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.green)
                        } else {
                            Button(endpoints.isInstalled(name) ? "Update" : "Install") {
                                endpoints.prepare(name)
                            }
                            .buttonStyle(.bordered)
                            .disabled(endpoints.building.contains(name))
                        }
                        if endpoints.isInstalled(name) {
                            Menu {
                                Button("Reinstall") { endpoints.prepare(name) }
                                Button("Remove Device", role: .destructive) {
                                    endpoints.prepare(name, uninstall: true)
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                            }
                            .menuStyle(.borderlessButton)
                            .frame(width: 27)
                        }
                    }
                    .padding(13)
                    .background(Color.white.opacity(0.055),
                                in: RoundedRectangle(cornerRadius: 10))
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Image(systemName: bridge.running ? "checkmark.circle.fill" : "info.circle")
                        .foregroundStyle(bridge.running ? .green : .secondary)
                    Text("Audio bridge: " + bridge.status)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text("Your Scarlett remains the physical USB device. The named stereo devices are macOS audio endpoints. The C++ audio bridge mixes their signals into the Scarlett's hardware outputs, and the native USB controller manages supported Scarlett hardware settings.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("Choose only the buses you need in the installer. macOS will request administrator approval once. Unselected buses will not be installed. Reboot if Core Audio does not load the devices. Setup can interrupt ongoing recordings or calls.")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
            .padding(16)
            .background(Color.white.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 9))
            if !endpoints.building.isEmpty {
                ProgressView("Preparing audio drivers...")
            }
            Text(endpoints.message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(26)
    }
}
