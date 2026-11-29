import AudioRouterCore
import Combine
import SwiftUI
import UniformTypeIdentifiers

@main
struct ScarlettMixerApp: App {
    @StateObject private var router = RouterManager(storeURL: StudioModel.routeURL)
    @StateObject private var studio = StudioModel()

    var body: some Scene {
        WindowGroup {
            StudioWindow()
                .environmentObject(router)
                .environmentObject(studio)
                .frame(minWidth: 950, minHeight: 620)
                .preferredColorScheme(.dark)
                .task { studio.restore(in: router); studio.startBridge(in: router); studio.startController(in: router) }
                .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
                    studio.refreshMeters()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 760)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Reset All Routing") { studio.resetAll(in: router) }
            }
        }
    }
}

enum UI {
    static let background = Color(red: 0.052, green: 0.057, blue: 0.069)
    static let sidebar = Color(red: 0.083, green: 0.091, blue: 0.108)
    static let panel = Color(red: 0.111, green: 0.119, blue: 0.138)
    static let edge = Color.white.opacity(0.09)
    static let red = Color(red: 1, green: 0.30, blue: 0.36)
    static let muted = Color(red: 0.57, green: 0.59, blue: 0.65)
}

enum StudioPage: String, CaseIterable, Identifiable {
    case mixer = "Mixer"
    case apps = "App Sources"
    case samples = "Soundboard"
    case routing = "Virtual Devices"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .mixer: return "slider.vertical.3"
        case .apps: return "square.stack.3d.up.fill"
        case .samples: return "square.grid.2x2.fill"
        case .routing: return "point.3.connected.trianglepath.dotted"
        }
    }
}

struct StudioWindow: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel
    @State private var page: StudioPage = .mixer

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 12) {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(UI.red)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("SCARLETT").font(.system(size: 14, weight: .black)).tracking(2)
                        Text("MIXER").font(.system(size: 11, weight: .medium))
                            .tracking(3).foregroundStyle(UI.muted)
                    }
                }.padding(.top, 24).padding(.bottom, 24)
                Text("WORKSPACE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2).foregroundStyle(UI.muted)
                ForEach(StudioPage.allCases) { item in
                    Button {
                        page = item
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.symbol).frame(width: 20)
                            Text(item.rawValue)
                            Spacer()
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .foregroundStyle(page == item ? .white : UI.muted)
                        .background(page == item ? UI.red.opacity(0.17) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Text("SOLO 4TH GEN")
                    .font(.system(size: 10, weight: .bold)).tracking(1)
                Text("Native audio routing")
                    .font(.system(size: 11)).foregroundStyle(UI.muted)
            }
            .padding(20)
            .frame(width: 212)
            .background(UI.sidebar)

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(page.rawValue.uppercased())
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .tracking(1)
                        Text("Independent application mixes • Scarlett output")
                            .font(.system(size: 12)).foregroundStyle(UI.muted)
                    }
                    Spacer()
                    Circle().fill(UI.red).frame(width: 7, height: 7)
                    Text("MAC AUDIO ENGINE").font(.system(size: 10, weight: .semibold))
                        .tracking(1.4).foregroundStyle(UI.muted)
                }
                .padding(.horizontal, 28).padding(.top, 28).padding(.bottom, 24)
                Divider().overlay(UI.edge)
                Group {
                    switch page {
                    case .mixer: MixerPanel()
                    case .apps: SourcesPanel()
                    case .samples: SoundboardPanel()
                    case .routing: VirtualPanel()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(UI.edge)
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(UI.red)
                    Text(studio.status)
                        .lineLimit(2)
                    Spacer()
                    Button("Rescan Apps") { router.refresh(); studio.restore(in: router) }
                        .buttonStyle(.bordered)
                }
                .font(.system(size: 11))
                .foregroundStyle(UI.muted)
                .padding(13)
            }
        }
        .background(UI.background)
        .tint(UI.red)
    }
}

struct MixerPanel: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel
    @State private var showAddBus = false
    @State private var newBus = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("CHANNEL STRIPS")
                        .font(.system(size: 11, weight: .bold)).tracking(1.7)
                    Text("Assign applications in App Sources. Adjust the bus level here.")
                        .font(.system(size: 12)).foregroundStyle(UI.muted)
                }
                Spacer()
                Button {
                    showAddBus = true
                } label: {
                    Label("New Channel", systemImage: "plus")
                }.buttonStyle(.borderedProminent)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 13) {
                    ForEach(studio.buses) { bus in
                        ChannelStrip(bus: bus)
                            .frame(width: 136, height: 440)
                    }
                }.padding(.vertical, 6)
            }
            Spacer(minLength: 2)
            HStack(spacing: 10) {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(UI.red)
                Text("MONITOR OUTPUT").font(.system(size: 10, weight: .bold))
                    .tracking(1.5).foregroundStyle(UI.muted)
                Picker("Output", selection: Binding(
                    get: { studio.selectedOutput(in: router)?.uid ?? "" },
                    set: { studio.setOutput($0, router: router) }
                )) {
                    ForEach(router.outputDevices.filter(\.canOutput)) { device in
                        Text(device.name).tag(device.uid)
                    }
                }.labelsHidden().frame(maxWidth: 320)
                Spacer()
            }
            .padding(17)
            .background(UI.panel, in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(26)
        .alert("Create a Channel", isPresented: $showAddBus) {
            TextField("Example: Browser, Discord, Music", text: $newBus)
            Button("Create") {
                if let bus = studio.addBus(named: newBus) {
                    studio.buildDevice(for: bus)
                }
                newBus = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Channels group app audio for independent faders and mix assignments.")
        }
    }
}

struct ChannelStrip: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel
    let bus: Bus
    @State private var askDelete = false
    var assigned: Int { router.apps.filter { studio.isEnabled($0.key) && studio.bus(for: $0.key) == bus }.count }
    var body: some View {
        VStack(spacing: 18) {
            RoundedRectangle(cornerRadius: 3)
                .fill(bus.tint)
                .frame(height: 4)
            Image(systemName: bus.symbol)
                .font(.system(size: 24)).foregroundStyle(bus.tint)
                .frame(height: 35)
            Text(bus.title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("\(assigned) APP\(assigned == 1 ? "" : "S")")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(UI.muted)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(bus.tint)
                        .frame(width: geometry.size.width * studio.peak(for: bus))
                }
            }
            .frame(height: 6)
            .accessibilityLabel("Audio level")
            .accessibilityValue("\(Int(studio.peak(for: bus) * 100)) percent")
            Slider(value: Binding(
                get: { studio.busGain(bus) },
                set: { studio.setBusGain($0, for: bus, router: router) }
            ), in: 0...1)
            .rotationEffect(.degrees(-90))
            .frame(width: 40, height: 170)
            .frame(maxWidth: .infinity)
            Text("\(Int(studio.busGain(bus) * 100))%")
                .monospacedDigit()
                .font(.system(size: 14, weight: .bold))
            Button {
                studio.setBusMuted(!studio.isMuted(bus), for: bus, router: router)
            } label: {
                Text(studio.isMuted(bus) ? "UNMUTE" : "MUTE")
                    .font(.system(size: 10, weight: .bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(studio.isMuted(bus) ? UI.red : UI.muted)
            if !Bus.defaults.contains(bus) {
                Button {
                    askDelete = true
                } label: {
                    Image(systemName: "trash").font(.system(size: 11))
                }
                .buttonStyle(.plain).foregroundStyle(UI.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(UI.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(UI.edge, lineWidth: 1))
        .confirmationDialog("Remove \(bus.title)?", isPresented: $askDelete) {
            Button("Delete Channel", role: .destructive) {
                studio.removeBus(bus, router: router)
            }
        } message: {
            Text("Apps on this channel will move to System.")
        }
    }
}

struct SourcesPanel: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Select an application, assign its channel, then switch routing on.")
                .font(.system(size: 13)).foregroundStyle(UI.muted)
            if router.apps.isEmpty {
                ContentUnavailableView("No audio applications found",
                                       systemImage: "speaker.slash",
                                       description: Text("Open a game, browser or music app, then rescan."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(router.apps) { app in
                            HStack(spacing: 13) {
                                Image(systemName: "app.connected.to.app.below.fill")
                                    .frame(width: 31, height: 31)
                                    .foregroundStyle(UI.red)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(app.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                    Text(app.isRunning ? (app.isPlaying ? "Playing audio" : "Running") : "Remembered")
                                        .font(.system(size: 10))
                                        .foregroundStyle(UI.muted)
                                }
                                Spacer(minLength: 6)
                                Picker("Bus", selection: Binding(
                                    get: { studio.bus(for: app.key) },
                                    set: { studio.setBus($0, for: app.key, router: router) }
                                )) {
                                    ForEach(studio.buses) { bus in
                                        Text(bus.title).tag(bus)
                                    }
                                }
                                .labelsHidden().frame(width: 148)
                                Toggle("Route", isOn: Binding(
                                    get: { studio.isEnabled(app.key) },
                                    set: { studio.setEnabled($0, for: app.key, router: router) }
                                ))
                                .labelsHidden().toggleStyle(.switch).frame(width: 52)
                                Slider(value: Binding(
                                    get: { studio.appGain(app.key) },
                                    set: { studio.setAppGain($0, for: app.key, router: router) }
                                ), in: 0...1)
                                .frame(width: 95)
                                Text("\(Int(studio.appGain(app.key) * 100))%")
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .frame(width: 33, alignment: .trailing)
                            }
                            .padding(.vertical, 10).padding(.horizontal, 15)
                            .background(UI.panel, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            HStack {
                Button("Discover background apps") { router.showsSystemProcesses.toggle() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Restore All Default Routes") { studio.resetAll(in: router) }
                    .buttonStyle(.bordered)
            }
        }.padding(26)
    }
}

struct SoundboardPanel: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Load WAV, AIFF or compatible audio files. Each pad sends audio to your selected physical output.")
                .font(.system(size: 12)).foregroundStyle(UI.muted)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(studio.pads.indices, id: \.self) { index in
                    VStack(spacing: 13) {
                        Button {
                            studio.playPad(index, router: router)
                        } label: {
                            VStack(spacing: 16) {
                                Image(systemName: "waveform")
                                    .font(.system(size: 25))
                                Text(studio.pads[index].label)
                                    .font(.system(size: 14, weight: .bold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .background(UI.red.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(UI.red.opacity(0.28)))
                        }.buttonStyle(.plain)
                        Button {
                            studio.importingPadIndex = index
                            studio.showFileImporter = true
                        } label: {
                            Label(studio.pads[index].path == nil ? "Import Sound" : "Replace Sound",
                                  systemImage: "square.and.arrow.down")
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.bordered)
                    }
                    .padding(16)
                    .background(UI.panel, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "mic.badge.plus")
                        .foregroundStyle(UI.red)
                    Text("SOUNDBOARD TO VIRTUAL MIC")
                        .font(.system(size: 11, weight: .bold)).tracking(1.2)
                    Spacer()
                    Text("\(Int(studio.effectsToMic * 100))%")
                        .monospacedDigit()
                }
                Slider(value: Binding(
                    get: { studio.effectsToMic },
                    set: { studio.setEffectsToMic($0) }
                ), in: 0...1)
                Text("At 0%, effects only play through the Scarlett monitor. Raise this level to include effects in the separate Mic virtual input for voice chat or streaming.")
                    .font(.system(size: 11)).foregroundStyle(UI.muted)
            }.padding(17).background(UI.panel, in: RoundedRectangle(cornerRadius: 12))
            Spacer()
        }
        .padding(26)
        .fileImporter(isPresented: $studio.showFileImporter, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result {
                studio.importSound(url, to: studio.importingPadIndex)
            }
        }
    }
}

struct VirtualPanel: View {
    @EnvironmentObject var router: RouterManager
    @EnvironmentObject var studio: StudioModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                Label("ROUTING ARCHITECTURE", systemImage: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 11, weight: .bold)).tracking(1.6)
                VStack(alignment: .leading, spacing: 12) {
                    Text("REAL COREAUDIO DEVICES")
                        .foregroundStyle(UI.red)
                        .font(.system(size: 11, weight: .bold))
                    Text("Each installed channel is a selectable macOS input and output device. OBS can capture each one independently. The C++ bridge mixes device audio into your Scarlett Solo.")
                    Text(studio.bridgeActive ? "Bridge is running" : "Bridge is stopped")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(studio.bridgeActive ? .green : UI.muted)
                    HStack(spacing: 12) {
                        Button(studio.bridgeActive ? "Stop Audio Bridge" : "Start Audio Bridge") {
                            if studio.bridgeActive { studio.stopBridge(in: router) }
                            else { studio.startBridge(in: router); studio.startController(in: router) }
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Open Device Installer") {
                            let pkg = Bundle.main.bundleURL.appendingPathComponent(
                                "Contents/Resources/ScarlettMixer-Devices.pkg"
                            )
                            if FileManager.default.fileExists(atPath: pkg.path) {
                                NSWorkspace.shared.open(pkg)
                            } else {
                                studio.status = "Device installer was not bundled."
                            }
                        }.buttonStyle(.bordered)
                    }
                    Text("Installing drivers requires administrator authorization and briefly interrupts audio. If the devices do not appear afterward, restart your Mac. Do not install during recording or streaming.")
                        .font(.system(size: 11)).foregroundStyle(UI.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(UI.panel, in: RoundedRectangle(cornerRadius: 12))
                Text("DETECTED OUTPUT DEVICES")
                    .font(.system(size: 11, weight: .bold)).tracking(1.6)
                ForEach(router.outputDevices.filter(\.canOutput)) { device in
                    HStack {
                        Image(systemName: device.transportKind == .virtual ? "cable.connector" : "hifispeaker")
                        Text(device.name)
                        Spacer()
                        Text("\(device.outputChannels) outputs")
                            .foregroundStyle(UI.muted)
                        if studio.selectedOutput(in: router)?.uid == device.uid {
                            Text("MONITOR").font(.system(size: 10, weight: .bold)).foregroundStyle(UI.red)
                        }
                    }
                    .font(.system(size: 12))
                    .padding(13)
                    .background(UI.panel, in: RoundedRectangle(cornerRadius: 10))
                }
                Text("INSTALLED CHANNELS")
                    .font(.system(size: 11, weight: .bold)).tracking(1.6)
                ForEach(studio.buses) { bus in
                    HStack {
                        Image(systemName: bus.symbol).foregroundStyle(bus.tint)
                        Text(bus.title)
                        Spacer()
                        if let _ = studio.virtualDevice(for: bus, router: router) {
                        Text("Available").foregroundStyle(.green)
                        if !Bus.defaults.contains(bus) {
                            Button("Uninstall") { studio.removeDevice(for: bus) }
                                .buttonStyle(.bordered)
                        }
                    } else {
                        Button(studio.buildingDevices.contains(bus) ? "Building…" : "Build Driver") {
                            studio.buildDevice(for: bus)
                        }
                        .disabled(studio.buildingDevices.contains(bus))
                        .buttonStyle(.bordered)
                    }
                    }
                    .font(.system(size: 12))
                    .padding(12)
                    .background(UI.panel, in: RoundedRectangle(cornerRadius: 10))
                }
                Text("New channels can build their own virtual audio drivers. macOS requires administrator approval to install or remove a device. Adding or deleting a driver restarts the audio service.")
                    .font(.system(size: 12)).foregroundStyle(UI.muted)
                Spacer()
            }.padding(26)
        }
    }
}
