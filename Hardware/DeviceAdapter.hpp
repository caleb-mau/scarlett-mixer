#pragma once
// Versioned, vendor-neutral capability model. No vendor-specific USB packets.
// Platform backends enumerate device audio I/O; hardware control is optional.
#include <cstdint>
#include <string>
#include <vector>

namespace scarlett::hardware {
enum class DriverFamily : std::uint8_t {
    genericCoreAudio, genericWASAPI, genericPipeWire,
    scarlett2, focusriteFCP, externalControl
};
enum class Capability : std::uint64_t {
    capture=1ULL<<0,
    playback=1ULL<<1,
    hardwareMonitor=1ULL<<2,
    inputGain=1ULL<<3,
    phantomPower=1ULL<<4,
    airMode=1ULL<<5,
    physicalRouting=1ULL<<6,
    outputPairSelect=1ULL<<7,
    meters=1ULL<<8,
    clockControl=1ULL<<9,
    hardwareDSP=1ULL<<10
};
constexpr std::uint64_t flag(Capability c) {
    return static_cast<std::uint64_t>(c);
}
struct DeviceDescriptor {
    std::string stableId;        // Local opaque identifier, never a public serial
    std::string displayName;
    DriverFamily controller=DriverFamily::genericCoreAudio;
    std::uint16_t vendorId=0;
    std::uint16_t productId=0;
    std::uint32_t firmwareVersion=0; // 0 means unknown
    unsigned inputChannels=0;
    unsigned outputChannels=0;
    std::vector<unsigned> sampleRates;
    std::uint64_t capabilities=0;
    bool has(Capability feature)const noexcept{
        return (capabilities&flag(feature))!=0;
    }
};
enum class Result : std::uint8_t {
    ok, unsupported, disconnected, busy, permissionDenied, invalidValue, failed
};

// The UI and mixer graph depend on capabilities, not Focusrite product names.
// OS audio I/O is opened by the platform backend; the vendor control session
// only changes explicitly advertised hardware settings. Never flash firmware
// or change USB configuration as part of normal mix adjustments.
class DeviceControl {
public:
    virtual ~DeviceControl()=default;
    virtual DeviceDescriptor describe()const=0;
    virtual Result open()=0;
    virtual void close()noexcept=0;
    virtual Result readControl(Capability feature,unsigned channel,float& value)=0;
    virtual Result setControl(Capability feature,unsigned channel,float value)=0;
};
} // namespace scarlett::hardware
