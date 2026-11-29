#include <AudioToolbox/AudioToolbox.h>
#include <AudioUnit/AudioUnit.h>
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <csignal>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace {
constexpr UInt32 maxFrames = 4096;
constexpr size_t ringFrames = 1u << 16;
constexpr size_t ringMask = ringFrames - 1;
constexpr double sampleRate = 48000;
std::atomic<bool> running{true};

void onStop(int) { running.store(false, std::memory_order_relaxed); }

std::string asString(CFStringRef value) {
    if (!value) return {};
    char buf[1024];
    if (!CFStringGetCString(value, buf, sizeof(buf), kCFStringEncodingUTF8)) return {};
    return buf;
}

std::string readString(AudioObjectID id, AudioObjectPropertySelector selector) {
    AudioObjectPropertyAddress address{selector, kAudioObjectPropertyScopeGlobal,
                                        kAudioObjectPropertyElementMain};
    CFStringRef value = nullptr;
    UInt32 size = sizeof(value);
    if (AudioObjectGetPropertyData(id, &address, 0, nullptr, &size, &value) != noErr)
        return {};
    const std::string output = asString(value);
    if (value) CFRelease(value);
    return output;
}

std::vector<AudioObjectID> allDevices() {
    AudioObjectPropertyAddress address{kAudioHardwarePropertyDevices,
                                        kAudioObjectPropertyScopeGlobal,
                                        kAudioObjectPropertyElementMain};
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &address, 0, nullptr, &size) != noErr)
        return {};
    std::vector<AudioObjectID> ids(size / sizeof(AudioObjectID));
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, nullptr,
                                   &size, ids.data()) != noErr) return {};
    return ids;
}

AudioObjectID findDevice(const std::string& nameOrUID) {
    for (auto id : allDevices()) {
        const auto name = readString(id, kAudioObjectPropertyName);
        const auto uid = readString(id, kAudioDevicePropertyDeviceUID);
        if (name == nameOrUID || uid == nameOrUID) return id;
    }
    return kAudioObjectUnknown;
}

void require(OSStatus code, const std::string& action) {
    if (code == noErr) return;
    std::cerr << "ERROR " << action << " OSStatus=" << code << '\n';
    throw std::runtime_error(action + ": " + std::to_string(code));
}

void require48k(AudioObjectID device) {
    AudioObjectPropertyAddress address{kAudioDevicePropertyNominalSampleRate,
                                        kAudioObjectPropertyScopeGlobal,
                                        kAudioObjectPropertyElementMain};
    Float64 rate = 0.0;
    UInt32 size = sizeof(rate);
    require(AudioObjectGetPropertyData(device, &address, 0, nullptr, &size, &rate),
            "Read audio device sample rate");
    if (std::abs(rate - sampleRate) > 1) {
        throw std::runtime_error("Device " +
            readString(device, kAudioObjectPropertyName) +
            " is " + std::to_string(rate) +
            " Hz; bridge currently requires 48000 Hz. "
            "Change the rate yourself in Audio MIDI Setup.");
    }
}

AudioStreamBasicDescription stereoFloatFormat() {
    AudioStreamBasicDescription f{};
    f.mSampleRate = sampleRate;
    f.mFormatID = kAudioFormatLinearPCM;
    f.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked |
                     kAudioFormatFlagIsNonInterleaved;
    f.mBytesPerPacket = sizeof(float);
    f.mFramesPerPacket = 1;
    f.mBytesPerFrame = sizeof(float);
    f.mChannelsPerFrame = 2;
    f.mBitsPerChannel = 32;
    return f;
}

AudioUnit newHALUnit(bool capture, AudioObjectID device) {
    AudioComponentDescription desc{};
    desc.componentType = kAudioUnitType_Output;
    desc.componentSubType = kAudioUnitSubType_HALOutput;
    desc.componentManufacturer = kAudioUnitManufacturer_Apple;
    const auto component = AudioComponentFindNext(nullptr, &desc);
    if (!component) throw std::runtime_error("HAL AudioUnit unavailable");
    AudioUnit unit = nullptr;
    require(AudioComponentInstanceNew(component, &unit), "Create HAL AudioUnit");
    UInt32 input = capture ? 1 : 0;
    UInt32 output = capture ? 0 : 1;
    require(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO,
                                 kAudioUnitScope_Input, 1, &input, sizeof(input)),
            "Configure input IO");
    require(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO,
                                 kAudioUnitScope_Output, 0, &output, sizeof(output)),
            "Configure output IO");
    require(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                                 kAudioUnitScope_Global, 0, &device, sizeof(device)),
            "Select audio device");
    const auto format = stereoFloatFormat();
    require(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat,
                                 capture ? kAudioUnitScope_Output : kAudioUnitScope_Input,
                                 capture ? 1 : 0, &format, sizeof(format)),
            "Configure stereo float PCM");
    UInt32 frames = maxFrames;
    AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice,
                         kAudioUnitScope_Global, 0, &frames, sizeof(frames));
    return unit;
}

// One single producer and one single consumer per buffer. Never block or
// allocate in a Core Audio callback.
struct StereoRing {
    std::array<std::vector<float>, 2> channel;
    std::atomic<uint64_t> produced{0};
    std::atomic<uint64_t> consumed{0};
    StereoRing() {
        for (auto& c : channel) c.resize(ringFrames);
    }
    void push(const float* l, const float* r, size_t frames) {
        const auto head = produced.load(std::memory_order_relaxed);
        const auto tail = consumed.load(std::memory_order_acquire);
        const auto count = std::min(frames, ringFrames - static_cast<size_t>(std::min<uint64_t>(ringFrames, head - tail)));
        for (size_t i = 0; i < count; ++i) {
            channel[0][(head + i) & ringMask] = l[i];
            channel[1][(head + i) & ringMask] = r[i];
        }
        produced.store(head + count, std::memory_order_release);
    }
    void addTo(float* l, float* r, size_t frames, float gain) {
        const auto tail = consumed.load(std::memory_order_relaxed);
        const auto head = produced.load(std::memory_order_acquire);
        const auto count = std::min(frames, static_cast<size_t>(head - tail));
        for (size_t i = 0; i < count; ++i) {
            l[i] += channel[0][(tail + i) & ringMask] * gain;
            r[i] += channel[1][(tail + i) & ringMask] * gain;
        }
        consumed.store(tail + count, std::memory_order_release);
    }
};

struct StereoList {
    UInt32 count = 2;
    AudioBuffer buffers[2];
};

struct InputBus {
    std::string name;
    AudioUnit unit = nullptr;
    StereoRing ring;
    StereoRing effectsMicFeed;
    bool isEffects = false;
    std::array<std::array<float, maxFrames>, 2> scratch{};
    std::atomic<float> gain{1.0f};
    std::atomic<uint64_t> callbacks{0};
    std::atomic<uint64_t> errors{0};
    std::atomic<float> inputPeak{0.0f};

    explicit InputBus(std::string name, AudioObjectID device)
        : name(std::move(name)), unit(newHALUnit(true, device)) {
        isEffects = this->name == "Effects";
        AURenderCallbackStruct cb{&InputBus::onInput, this};
        require(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_SetInputCallback,
                                     kAudioUnitScope_Global, 0, &cb, sizeof(cb)),
                "Input callback for " + this->name);
        require(AudioUnitInitialize(unit), "Initialize " + this->name);
    }

    static OSStatus onInput(void* ref, AudioUnitRenderActionFlags* flags,
                            const AudioTimeStamp* ts, UInt32, UInt32 frames,
                            AudioBufferList*) {
        auto* self = static_cast<InputBus*>(ref);
        if (frames > maxFrames) { self->errors.fetch_add(1, std::memory_order_relaxed); return noErr; }
        StereoList storage{};
        for (int i = 0; i < 2; ++i) {
            storage.buffers[i].mNumberChannels = 1;
            storage.buffers[i].mDataByteSize = frames * sizeof(float);
            storage.buffers[i].mData = self->scratch[i].data();
        }
        const auto code = AudioUnitRender(self->unit, flags, ts, 1, frames,
                                           reinterpret_cast<AudioBufferList*>(&storage));
        if (code == noErr) {
            self->ring.push(self->scratch[0].data(), self->scratch[1].data(), frames);
            float peak = 0.0f;
            for (UInt32 i = 0; i < frames; ++i) {
                peak = std::max(peak, std::fabs(self->scratch[0][i]));
                peak = std::max(peak, std::fabs(self->scratch[1][i]));
            }
            self->inputPeak.store(peak, std::memory_order_relaxed);
            if (self->isEffects)
                self->effectsMicFeed.push(self->scratch[0].data(), self->scratch[1].data(), frames);
            self->callbacks.fetch_add(1, std::memory_order_relaxed);
        } else {
            self->errors.fetch_add(1, std::memory_order_relaxed);
        }
        return noErr;
    }

    void start() { require(AudioOutputUnitStart(unit), "Start input " + name); }
    ~InputBus() {
        if (unit) { AudioOutputUnitStop(unit); AudioUnitUninitialize(unit);
                    AudioComponentInstanceDispose(unit); }
    }
};

struct Monitor {
    AudioUnit unit = nullptr;
    std::vector<std::unique_ptr<InputBus>> inputs;

    explicit Monitor(AudioObjectID output) {
        unit = newHALUnit(false, output);
        AURenderCallbackStruct cb{&Monitor::render, this};
        require(AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback,
                                     kAudioUnitScope_Input, 0, &cb, sizeof(cb)),
                "Output render callback");
        require(AudioUnitInitialize(unit), "Initialize Scarlett output");
    }
    static OSStatus render(void* ref, AudioUnitRenderActionFlags*,
                           const AudioTimeStamp*, UInt32, UInt32 frames,
                           AudioBufferList* out) {
        auto* self = static_cast<Monitor*>(ref);
        if (!out || out->mNumberBuffers < 2) return noErr;
        auto* l = static_cast<float*>(out->mBuffers[0].mData);
        auto* r = static_cast<float*>(out->mBuffers[1].mData);
        std::fill_n(l, frames, 0.0f);
        std::fill_n(r, frames, 0.0f);
        for (const auto& bus : self->inputs) {
            bus->ring.addTo(l, r, frames, bus->gain.load(std::memory_order_relaxed));
        }
        for (UInt32 i = 0; i < frames; ++i) {
            l[i] = std::clamp(l[i], -1.0f, 1.0f);
            r[i] = std::clamp(r[i], -1.0f, 1.0f);
        }
        return noErr;
    }
    void start() {
        for (auto& in : inputs) in->start();
        require(AudioOutputUnitStart(unit), "Start Scarlett monitor");
    }
    ~Monitor() {
        if (unit) { AudioOutputUnitStop(unit); AudioUnitUninitialize(unit);
                    AudioComponentInstanceDispose(unit); }
    }
};


// Optional capture path: physical Scarlett input 1 -> independent stereo
// virtual "Mic" input. Soundboard effects may be mixed in independently.
// No microphone monitoring is sent to the speakers unless added separately.
struct MicRelay {
    InputBus microphone;
    InputBus* effects = nullptr;
    AudioUnit output = nullptr;
    std::atomic<float> microphoneGain{1.0f};
    std::atomic<float> effectsGain{0.0f};

    MicRelay(AudioObjectID physicalInput, AudioObjectID virtualMic, InputBus* fx)
        : microphone("HardwareMic", physicalInput), effects(fx) {
        output = newHALUnit(false, virtualMic);
        AURenderCallbackStruct cb{&MicRelay::render, this};
        require(AudioUnitSetProperty(output, kAudioUnitProperty_SetRenderCallback,
                                     kAudioUnitScope_Input, 0, &cb, sizeof(cb)),
                "Virtual mic render callback");
        require(AudioUnitInitialize(output), "Initialize virtual microphone");
    }

    static OSStatus render(void* ref, AudioUnitRenderActionFlags*,
                           const AudioTimeStamp*, UInt32, UInt32 frames,
                           AudioBufferList* out) {
        auto* self = static_cast<MicRelay*>(ref);
        if (!out || out->mNumberBuffers < 2) return noErr;
        auto* l = static_cast<float*>(out->mBuffers[0].mData);
        auto* r = static_cast<float*>(out->mBuffers[1].mData);
        std::fill_n(l, frames, 0.0f);
        std::fill_n(r, frames, 0.0f);
        self->microphone.ring.addTo(l, r, frames,
                                    self->microphoneGain.load(std::memory_order_relaxed));
        // Scarlett Solo 4th Gen: input 1 = instrument, input 2 = XLR mic.
        // Use the right input channel for the virtual microphone, in mono.
        std::copy_n(r, frames, l);
        if (self->effects) {
            self->effects->effectsMicFeed.addTo(l, r, frames,
                                                 self->effectsGain.load(std::memory_order_relaxed));
        }
        for (UInt32 i = 0; i < frames; ++i) {
            l[i] = std::clamp(l[i], -1.0f, 1.0f);
            r[i] = std::clamp(r[i], -1.0f, 1.0f);
        }
        return noErr;
    }

    void start() {
        microphone.start();
        require(AudioOutputUnitStart(output), "Start virtual microphone output");
    }
    ~MicRelay() {
        if (output) {
            AudioOutputUnitStop(output);
            AudioUnitUninitialize(output);
            AudioComponentInstanceDispose(output);
        }
    }
};

void updateGains(Monitor& mixer, MicRelay* microphone, const std::filesystem::path& file) {
    std::ifstream in(file);
    if (!in) return;
    std::string line;
    while (std::getline(in, line)) {
        const auto split = line.find_last_of(" \t");
        if (split == std::string::npos) continue;
        const std::string key = line.substr(0, split);
        float value = 0.0f;
        try {
            value = std::stof(line.substr(split + 1));
        } catch (const std::exception&) {
            continue;
        }
        if (!std::isfinite(value)) continue;
        if (microphone) {
            if (key == "Mic")
                microphone->microphoneGain.store(std::clamp(value, 0.0f, 1.0f));
            if (key == "EffectsToMic")
                microphone->effectsGain.store(std::clamp(value, 0.0f, 1.0f));
        }
        for (auto& bus : mixer.inputs) {
            if (bus->name == key)
                bus->gain.store(std::clamp(value, 0.0f, 1.0f),
                                std::memory_order_relaxed);
        }
    }
}

} // namespace

int main(int argc, char* argv[]) {
    if (argc > 1 && std::string(argv[1]) == "--self-test") {
        StereoRing buffer;
        std::array<float, 256> left{}, right{}, outputL{}, outputR{};
        for (size_t i = 0; i < left.size(); ++i) {
            left[i] = static_cast<float>(i) / 1024.0f;
            right[i] = -left[i];
        }
        buffer.push(left.data(), right.data(), left.size());
        buffer.addTo(outputL.data(), outputR.data(), outputL.size(), 0.5f);
        bool success = true;
        for (size_t i = 0; i < left.size(); ++i) {
            if (std::fabs(outputL[i] - left[i] * 0.5f) > 0.000001f ||
                std::fabs(outputR[i] - right[i] * 0.5f) > 0.000001f)
                success = false;
        }
        if (buffer.produced.load() != buffer.consumed.load()) success = false;
        std::fill(outputL.begin(), outputL.end(), 0.0f);
        buffer.addTo(outputL.data(), outputR.data(), outputL.size(), 1.0f);
        for (float value : outputL) if (value != 0.0f) success = false;
        std::cout << (success ? "RING_SELF_TEST_OK" : "RING_SELF_TEST_FAILED") << "\n";
        return success ? 0 : 1;
    }
    if (argc > 1 && std::string(argv[1]) == "--list-devices") {
        for (auto id : allDevices())
            std::cout << readString(id, kAudioObjectPropertyName) << " : "
                      << readString(id, kAudioDevicePropertyDeviceUID) << "\n";
        return 0;
    }
    std::signal(SIGINT, onStop);
    std::signal(SIGTERM, onStop);
    const std::string output = argc > 1 ? argv[1] : "Scarlett Solo 4th Gen";
    const std::string settings = argc > 2 ? argv[2] : "";
    try {
        const AudioObjectID device = findDevice(output);
        if (device == kAudioObjectUnknown) {
            std::cerr << "Scarlett output not found: " << output << "\n";
            return 2;
        }
        require48k(device);
        Monitor monitor(device);
        // Discover every Core Audio endpoint created for a Scarlett user mix.
        // Users can add and remove buses, so this cannot be a fixed name list.
        const std::string prefix = "(Scarlett) ";
        for (auto virtualID : allDevices()) {
            const auto displayName = readString(virtualID, kAudioObjectPropertyName);
            if (!displayName.starts_with(prefix)) continue;
            const auto name = displayName.substr(prefix.size());
            if (name == "Mic") continue; // Microphone is a separate downstream bus.
            require48k(virtualID);
            monitor.inputs.push_back(std::make_unique<InputBus>(name, virtualID));
            std::cout << "INPUT " << displayName << " -> " << output << "\n";
        }
        if (monitor.inputs.empty()) {
            std::cerr << "No virtual output devices detected; install the virtual-device package.\n";
            return 3;
        }
        monitor.start();
        std::unique_ptr<MicRelay> mic;
        const auto virtualMic = findDevice("(Scarlett) Mic");
        if (virtualMic != kAudioObjectUnknown) {
            try {
                require48k(virtualMic);
                InputBus* fx = nullptr;
                for (auto& in : monitor.inputs) if (in->name == "Effects" || in->name == "Sounds") fx = in.get();
                mic = std::make_unique<MicRelay>(device, virtualMic, fx);
                mic->start();
                std::cout << "MIC Scarlett Input 1 -> Mic virtual input\\n";
            } catch (const std::exception& ex) {
                mic.reset();
                std::cerr << "WARN virtual microphone is unavailable: " << ex.what() << std::endl;
            }
        }
        std::cout << "READY virtual devices -> Scarlett @ 48000 Hz\n" << std::flush;
        auto lastStats = std::chrono::steady_clock::now();
        const auto meterFile = settings.empty() ? std::filesystem::path() :
            std::filesystem::path(settings).parent_path() / "bridge-meters.txt";
        while (running.load(std::memory_order_relaxed)) {
            if (!settings.empty()) updateGains(monitor, mic.get(), settings);
            if (!meterFile.empty()) {
                const auto stagingFile = meterFile.string() + ".tmp";
                {
                    std::ofstream out(stagingFile, std::ios::trunc);
                    for (const auto& bus : monitor.inputs)
                        out << bus->name << " "
                            << bus->inputPeak.load(std::memory_order_relaxed) *
                               bus->gain.load(std::memory_order_relaxed) << "\n";
                    if (mic)
                        out << "Mic "
                            << mic->microphone.inputPeak.load(std::memory_order_relaxed) *
                               mic->microphoneGain.load(std::memory_order_relaxed) << "\n";
                }
                std::error_code ec;
                std::filesystem::rename(stagingFile, meterFile, ec);
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(200));
            if (std::chrono::steady_clock::now() - lastStats >= std::chrono::seconds(10)) {
                for (auto& bus : monitor.inputs)
                    std::cout << "STATUS " << bus->name << " callbacks="
                              << bus->callbacks.load() << " errors="
                              << bus->errors.load() << "\n";
                std::cout << std::flush;
                lastStats = std::chrono::steady_clock::now();
            }
        }
    } catch (const std::exception& ex) {
        std::cerr << "FATAL " << ex.what() << "\n";
        return 1;
    }
    std::cout << "STOPPED\n";
    return 0;
}
