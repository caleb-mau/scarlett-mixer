import AudioRouterCore
import SwiftUI

/// Original Scarlett workstation overview influenced by the *interaction
/// patterns* of GoXLR: four prominent faders, clear I/O routing and profiles.
/// This view only invokes routes already implemented by StudioModel.
/// Independent monitor/broadcast/chat sends are intentionally not selectable
/// until the new audio engine actually implements them.
struct ScarlettStudioWorkspace: View {
    @EnvironmentObject private var mixer: StudioModel
    @EnvironmentObject private var router: RouterManager
    @EnvironmentObject private var hardware: ScarlettHardware
    @EnvironmentObject private var endpoints: ScarlettEndpoints

    private let accent = Color(red: 0.96, green: 0.28, blue: 0.34)
    private let muted = Color(red: 0.66, green: 0.69, blue: 0.73)
    private let panel = Color.white.opacity(0.055)
    private let swatches: [Color] = [.red, .cyan, .orange, .mint, .purple, .pink]

    private var visibleGroups: [String] {
        Array(mixer.appGroups.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 15) {
                    title("LIVE FADERS", subtitle: "Four primary mixes. All sources remain available in Mixer.")
                    fourFaders
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 14) {
                    title("YOUR SCARLETT", subtitle: "The only physical audio interface.")
                    connectionPanel
                    scenesPanel
                }
                .frame(width: 265, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    title("ROUTING MATRIX",
                          subtitle: "A source currently has one destination. Select a circle to change it.")
                    Spacer()
                    Label("LIVE ROUTES", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.green)
                }
                activeMatrix
            }
            .padding(18)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))

            outputBusRoadmap
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(accent.opacity(0.17))
                    .frame(width: 52, height: 52)
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("SCARLETT STUDIO")
                    .font(.system(size: 19, weight: .bold))
                    .tracking(0.6)
                Text("One physical interface. Your own software mixing console.")
                    .font(.system(size: 12))
                    .foregroundStyle(muted)
            }
            Spacer()
            HStack(spacing: 7) {
                Circle()
                    .fill(hardware.isConnected ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(hardware.isConnected ? "Hardware connected" : "Waiting for Scarlett")
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.06),
                        in: Capsule())
        }
        .padding(.bottom, 6)
    }

    private func title(_ heading: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(heading)
                .font(.system(size: 11, weight: .heavy))
                .tracking(1.3)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var fourFaders: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(visibleGroups, id: \.self) { group in
                let index = mixer.appGroups.firstIndex(of: group) ?? 0
                faderCard(group, color: swatches[index % swatches.count])
            }
        }
    }

    private func faderCard(_ group: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: 4, height: 23)
                Text(group.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .frame(height: 27)
            Text("\(Int((mixer.level(for: group) * 100).rounded()))%")
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Slider(value: Binding(
                get: { mixer.level(for: group) },
                set: { mixer.setLevel($0, group: group, router: router) }
            ), in: 0...1)
                .tint(color)
                .accessibilityLabel("\(group) mixer volume")
            HStack {
                Text(mixer.output(for: group) == "bus"
                     ? "VIRTUAL BUS"
                     : mixer.output(for: group) == "scarlett"
                       ? "SCARLETT" : "MAC OUTPUT")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            Button {
                mixer.setMute(!mixer.isMuted(group), group: group, router: router)
            } label: {
                Label(mixer.isMuted(group) ? "Unmute" : "Mute",
                      systemImage: mixer.isMuted(group) ? "speaker.slash.fill" : "speaker.wave.2")
                    .font(.system(size: 10, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(mixer.isMuted(group)
                                ? accent.opacity(0.25) : Color.white.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 10))
    }

    private var connectionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "cable.connector")
                    .foregroundStyle(accent)
                Text(hardware.deviceName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
            }
            Divider()
                .overlay(Color.white.opacity(0.06))
            hardwareField("Transport", value: "USB / Core Audio")
            hardwareField("Sample rate", value: hardware.sampleRateDescription)
            hardwareField("Inputs", value: "\(hardware.inputChannels) channels")
            hardwareField("Outputs", value: "\(hardware.outputChannels) channels")
            HStack(spacing: 6) {
                Circle()
                    .fill(hardware.isConnected ? Color.green : Color.orange)
                    .frame(width: 6, height: 6)
                Text(hardware.isConnected ? "Connected" : "Offline")
            }
            .font(.system(size: 10, weight: .medium))
        }
        .padding(15)
        .background(panel, in: RoundedRectangle(cornerRadius: 10))
    }

    private func hardwareField(_ label: String, value: String) -> some View {
        HStack(spacing: 7) {
            Text(label)
                .foregroundStyle(muted)
            Spacer(minLength: 3)
            Text(value)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .font(.system(size: 10))
    }

    private var scenesPanel: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("QUICK SCENES")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
            if mixer.scenes.isEmpty {
                Text("Save a scene in the Scenes tab to recall a complete software mix.")
                    .font(.system(size: 11))
                    .foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(mixer.scenes.prefix(3)) { scene in
                    Button {
                        mixer.loadScene(scene.id, router: router)
                    } label: {
                        HStack {
                            Image(systemName: "square.stack.3d.up")
                                .foregroundStyle(accent)
                            Text(scene.name)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "play.fill")
                                .foregroundStyle(muted)
                        }
                        .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 10))
    }

    private var activeMatrix: some View {
        ScrollView(.horizontal) {
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                GridRow {
                    Text("OUTPUT / INPUT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(muted)
                        .frame(width: 172, alignment: .leading)
                    ForEach(mixer.appGroups, id: \.self) { group in
                        Text(group.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 86)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 10)
                matrixRow("Mac output", detail: "System default", destination: "system")
                matrixRow("Scarlett monitor", detail: "Physical outputs 1–2", destination: "scarlett")
                matrixRow("Named app bus", detail: "Optional Core Audio device", destination: "bus")
            }
            .padding(4)
        }
        .scrollIndicators(.visible)
    }

    private func matrixRow(_ name: String, detail: String, destination: String) -> some View {
        GridRow {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 11, weight: .medium))
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundStyle(muted)
            }
            .frame(width: 172, height: 55, alignment: .leading)
            ForEach(mixer.appGroups, id: \.self) { group in
                let canRoute = destination == "system" ||
                    (destination == "scarlett" && hardware.isConnected) ||
                    (destination == "bus" && endpoints.isAvailable(group))
                let selected = mixer.output(for: group) == destination
                Button {
                    mixer.setOutput(destination, for: group, router: router)
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 19))
                        .foregroundStyle(selected ? accent :
                                         canRoute ? Color.white.opacity(0.35) :
                                         Color.white.opacity(0.12))
                        .frame(width: 86, height: 55)
                        .background(selected ? accent.opacity(0.095) :
                                    Color.black.opacity(0.13),
                                    in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(!canRoute)
                .help(canRoute
                      ? "Send \(group) to \(name)"
                      : "This output is not available")
            }
        }
    }

    private var outputBusRoadmap: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.branch")
                    .foregroundStyle(accent)
                Text("INDEPENDENT STREAM & CHAT MIXES")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.7)
                Spacer()
                Text("ENGINE IN DEVELOPMENT")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(muted)
            }
            Text("GoXLR can send one input to several outputs. Scarlett Mixer currently has only one live destination per group. The upcoming multi-send engine will add independent Broadcast, Chat Mic and Monitor mixes without turning every logical fader into a macOS audio device.")
                .font(.system(size: 11))
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 9) {
                futureBus("MONITOR", icon: "headphones",
                          detail: "Scarlett physical output")
                futureBus("BROADCAST", icon: "dot.radiowaves.left.and.right",
                          detail: "Optional capture endpoint")
                futureBus("CHAT MIC", icon: "mic",
                          detail: "Feedback-safe mix")
            }
        }
        .padding(18)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func futureBus(_ name: String, icon: String, detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(muted)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.system(size: 9, weight: .bold))
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundStyle(muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Color.black.opacity(0.16),
                    in: RoundedRectangle(cornerRadius: 7))
    }
}
