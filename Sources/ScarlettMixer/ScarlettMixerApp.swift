import AudioRouterCore
import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

private enum Palette {
    static let bg = Color(red: 0.058, green: 0.061, blue: 0.070)
    static let panel = Color(red: 0.105, green: 0.112, blue: 0.125)
    static let line = Color.white.opacity(0.08)
    static let muted = Color(red: 0.60, green: 0.62, blue: 0.65)
    static let scarlett = Color(red: 0.96, green: 0.28, blue: 0.34)
    static let colors: [Color] = [
        scarlett, .cyan, Color(red: 0.58, green: 0.73, blue: 1),
        .orange, .green, .purple, .mint, .yellow
    ]
}

@main
struct ScarlettMixerApp: App {
    @StateObject private var router = RouterManager(storeURL: StudioModel.routeURL)
    @StateObject private var mixer = StudioModel()
    @StateObject private var hardware = ScarlettHardware()

    var body: some Scene {
        WindowGroup {
            MixerWindow()
                .environmentObject(router)
                .environmentObject(mixer)
                .environmentObject(hardware)
                .frame(minWidth: 870, minHeight: 680)
                .preferredColorScheme(.dark)
                .task {
                    hardware.refresh()
                    mixer.restore(router: router)
                    mixer.startController(router: router)
                }
                .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
                    let wasConnected = hardware.isConnected
                    hardware.refresh()
                    if wasConnected && !hardware.isConnected { mixer.disconnect(router: router) }
                    if !wasConnected && hardware.isConnected { mixer.restore(router: router) }
                }
                .onReceive(router.$apps) { apps in
                    mixer.refreshKnownApps(apps, router: router)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1150, height: 810)
    }
}

private struct MixerWindow: View {
    @EnvironmentObject private var router: RouterManager
    @EnvironmentObject private var mixer: StudioModel
    @EnvironmentObject private var hardware: ScarlettHardware

    @State private var showNewGroup = false
    @State private var newGroupName = ""
    @State private var appSearch = ""

    private var filteredApps: [RoutedApp] {
        router.apps.filter {
            !$0.isSystemProcess &&
            (appSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(appSearch))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        sectionTitle("YOUR MIXER", detail: "Adjust each sound independently.")
                        Spacer()
                        Button {
                            showNewGroup = true
                        } label: {
                            Label("Add Mix", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.scarlett)
                    }
                    channelStrips
                    appsSection
                    soundboard
                }
                .padding(26)
            }
            .scrollIndicators(.visible)
            footer
        }
        .background(Palette.bg)
        .tint(Palette.scarlett)
        .alert("Add a Mix", isPresented: $showNewGroup) {
            TextField("Example: Minecraft, Spotify, Calls", text: $newGroupName)
            Button("Add") {
                mixer.addGroup(newGroupName)
                newGroupName = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Give your mix a name. Then assign apps to it below.")
        }
        .fileImporter(isPresented: Binding(
            get: { mixer.selectedPadForImport != nil },
            set: { if !$0 { mixer.selectedPadForImport = nil } }
        ), allowedContentTypes: [.audio]) { result in
            let index = mixer.selectedPadForImport
            mixer.selectedPadForImport = nil
            if case .success(let url) = result, let index {
                mixer.importSound(url, index: index)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 9)
                .fill(Palette.scarlett)
                .frame(width: 41, height: 41)
                .overlay {
                    Image(systemName: "waveform")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text("SCARLETT")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(2.7)
                Text("MIXER")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(2.5)
                    .foregroundStyle(Palette.muted)
            }
            Spacer()
            HStack(spacing: 7) {
                Circle()
                    .fill(hardware.isConnected ? .green : Palette.scarlett)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hardware.isConnected ? hardware.deviceName : "Scarlett not connected")
                        .font(.system(size: 12, weight: .semibold))
                    Text(hardware.isConnected
                         ? "Detected automatically over USB"
                         : "Connect your Scarlett to start mixing")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 10))
            Menu {
                Button("Refresh Apps") { router.refresh() }
                Button("Reset All Levels") { mixer.resetMix(router: router) }
                Divider()
                Button("Open Focusrite Hardware Settings") {
                    if let url = NSWorkspace.shared.urlForApplication(
                        withBundleIdentifier: "com.focusrite.control") {
                        NSWorkspace.shared.open(url)
                    } else {
                        mixer.message = "Focusrite Control 2 is not installed."
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 36, height: 36)
                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 9))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 38)
        }
        .padding(.horizontal, 26)
        .padding(.top, 27)
        .padding(.bottom, 21)
        .background(Palette.panel.opacity(0.5))
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private func sectionTitle(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .heavy))
                .tracking(1.5)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
        }
    }

    private var channelStrips: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(mixer.groups, id: \.self) { name in
                    GroupStrip(name: name, color: Palette.colors[
                        (mixer.groups.firstIndex(of: name) ?? 0) % Palette.colors.count
                    ])
                    .frame(width: 142, height: 325)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .disabled(!hardware.isConnected)
    }

    private var appsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionTitle("APPS", detail: "Choose which mix each app belongs to.")
                Spacer()
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Find an app", text: $appSearch)
                    .textFieldStyle(.plain)
                    .frame(width: 125)
                    .font(.system(size: 12))
                Button {
                    router.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 2)

            if filteredApps.isEmpty {
                HStack(spacing: 11) {
                    Image(systemName: "square.stack.3d.up.slash")
                    Text("Open a game, browser or music app to see it here.")
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
            } else {
                LazyVStack(spacing: 7) {
                    ForEach(filteredApps) { app in
                        HStack(spacing: 12) {
                            Image(systemName: "app.fill")
                                .foregroundStyle(Palette.scarlett)
                                .frame(width: 25)
                            Text(app.name)
                                .lineLimit(1)
                                .font(.system(size: 13, weight: .medium))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Picker("Mix", selection: Binding(
                                get: { mixer.group(for: app.key) },
                                set: { mixer.setGroup($0, for: app.key, router: router) }
                            )) {
                                ForEach(mixer.appGroups, id: \.self) {
                                    Text($0).tag($0)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 165)

                            Slider(value: Binding(
                                get: { mixer.appLevel(for: app.key) },
                                set: { mixer.setAppLevel($0, appKey: app.key, router: router) }
                            ), in: 0...1)
                            .frame(width: 115)
                            Text("\(Int(mixer.appLevel(for: app.key) * 100))%")
                                .monospacedDigit()
                                .font(.system(size: 11, weight: .medium))
                                .frame(width: 36, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
        }
        .disabled(!hardware.isConnected)
    }

    private var soundboard: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("SOUNDS", detail: "Press a pad to play a sound in your current audio.")
            HStack(spacing: 12) {
                ForEach(mixer.pads.indices, id: \.self) { index in
                    VStack(spacing: 7) {
                        Button {
                            mixer.playSound(index)
                        } label: {
                            VStack(spacing: 7) {
                                Image(systemName: "waveform")
                                    .font(.system(size: 19))
                                Text(mixer.pads[index].label)
                                    .font(.system(size: 11, weight: .bold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 76)
                            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(Palette.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        Button(mixer.pads[index].filePath == nil ? "Add sound" : "Change sound") {
                            mixer.selectedPadForImport = index
                        }
                        .font(.system(size: 11))
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.scarlett)
                    }
                }
            }
        }
        .disabled(!hardware.isConnected)
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Circle().fill(hardware.isConnected ? .green : Palette.scarlett)
                .frame(width: 6, height: 6)
            Text(mixer.message)
                .lineLimit(1)
            Spacer()
            Text("One Scarlett. One mixer.")
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, 26)
        .padding(.vertical, 13)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}

private struct GroupStrip: View {
    @EnvironmentObject private var router: RouterManager
    @EnvironmentObject private var mixer: StudioModel

    let name: String
    let color: Color
    @State private var confirmDelete = false

    private var assignedCount: Int {
        router.apps.filter { mixer.group(for: $0.key) == name }.count
    }

    var body: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(height: 4)
            HStack {
                Text(name.uppercased())
                    .font(.system(size: 11, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer(minLength: 0)
                if !StudioModel.defaults.contains(name) {
                    Button {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(name == "Sounds" ? "Soundboard" : "\(assignedCount) apps")
                .font(.system(size: 10))
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)

            Slider(value: Binding(
                get: { mixer.level(for: name) },
                set: { mixer.setLevel($0, group: name, router: router) }
            ), in: 0...1)
            .rotationEffect(.degrees(-90))
            .frame(width: 42, height: 157)
            .frame(maxWidth: .infinity)

            Text("\(Int(mixer.level(for: name) * 100))%")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Button {
                mixer.setMute(!mixer.isMuted(name), group: name, router: router)
            } label: {
                Text(mixer.isMuted(name) ? "UNMUTE" : "MUTE")
                    .font(.system(size: 10, weight: .bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(mixer.isMuted(name) ? Palette.scarlett : Palette.muted)
        }
        .padding(15)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line))
        .confirmationDialog("Delete \(name)?", isPresented: $confirmDelete) {
            Button("Delete Mix", role: .destructive) {
                mixer.deleteGroup(name, router: router)
            }
        } message: {
            Text("Its apps will return to the System mix.")
        }
    }
}
