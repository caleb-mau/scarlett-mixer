#pragma once

// MixSpan's original capability-driven *control-plane* device selector.
// Registry declarations never load arbitrary device drivers, touch USB,
// flash firmware, or run inside the audio callback.
//
// The OS supplies generic PCM input/output independently; vendor-specific
// adapters are optional built-in implementations vetted for model+firmware.

#include "DeviceAdapter.hpp"

#include <cstdint>
#include <functional>
#include <limits>
#include <memory>
#include <utility>
#include <vector>

namespace mixspan::hardware {
using scarlett::hardware::Capability;
using scarlett::hardware::DeviceControl;
using scarlett::hardware::DeviceDescriptor;
using scarlett::hardware::DriverFamily;
using scarlett::hardware::Result;
using scarlett::hardware::flag;

class GenericOsAudioControl final : public DeviceControl {
 public:
  explicit GenericOsAudioControl(DeviceDescriptor device)
      : device_(std::move(device)) {
    // Never inherit unverified hardware permissions from user/manifests.
    device_.capabilities =
        (device_.inputChannels ? flag(Capability::capture) : 0ULL) |
        (device_.outputChannels ? flag(Capability::playback) : 0ULL);
  }
  DeviceDescriptor describe() const override {return device_;}
  Result open() override {return Result::ok;}  // No vendor USB session claimed.
  void close() noexcept override {}
  Result readControl(Capability,unsigned,float&) override {
    return Result::unsupported;
  }
  Result setControl(Capability,unsigned,float) override {
    return Result::unsupported;
  }
 private:
  DeviceDescriptor device_;
};

struct AdapterSpec {
  std::uint16_t vendorId=0;
  std::uint16_t productId=0;
  std::uint32_t minFirmware=0;
  std::uint32_t maxFirmware=0;
  DriverFamily family=DriverFamily::externalControl;
  std::function<std::unique_ptr<DeviceControl>(const DeviceDescriptor &)> create;
};

// A single serialized control thread owns the registry. There is no
// simultaneous mutation and lookup and no native DLL loading from JSON.
class DeviceAdapterRegistry {
 public:
  bool registerAdapter(AdapterSpec spec) {
    if (!spec.create || spec.vendorId==0 || spec.productId==0 ||
        spec.minFirmware==0 || spec.maxFirmware<spec.minFirmware ||
        spec.family==DriverFamily::genericCoreAudio ||
        spec.family==DriverFamily::genericWASAPI ||
        spec.family==DriverFamily::genericPipeWire) {
      return false;
    }
    for (const auto &other : specs_) {
      if (other.vendorId==spec.vendorId && other.productId==spec.productId &&
          !(spec.maxFirmware<other.minFirmware ||
            other.maxFirmware<spec.minFirmware)) {
        return false; // Reject ambiguous overlapping firmware mappings.
      }
    }
    specs_.push_back(std::move(spec));
    return true;
  }

  enum class ResolutionStatus {
    specialized, unrecognizedDevice, unknownFirmware,
    unsupportedFirmware, factoryReturnedNull
  };
  struct Resolution {
    std::unique_ptr<DeviceControl> control;
    ResolutionStatus status;
  };

  // Resolution constructs a control object only; it does not open hardware.
  Resolution resolveWithStatus(const DeviceDescriptor &device) const {
    auto status = ResolutionStatus::unrecognizedDevice;
    for (const auto &spec : specs_) {
      if (device.vendorId != spec.vendorId ||
          device.productId != spec.productId) continue;
      if (device.firmwareVersion == 0) {
        status = ResolutionStatus::unknownFirmware;
        break;
      }
      status = ResolutionStatus::unsupportedFirmware;
      if (device.firmwareVersion < spec.minFirmware ||
          device.firmwareVersion > spec.maxFirmware) continue;
      auto control = spec.create(device);
      if (control) return {std::move(control), ResolutionStatus::specialized};
      status = ResolutionStatus::factoryReturnedNull;
      break;
    }
    return {std::make_unique<GenericOsAudioControl>(device), status};
  }

  std::unique_ptr<DeviceControl> resolve(const DeviceDescriptor &device) const {
    return resolveWithStatus(device).control;
  }

  std::size_t registeredAdapters() const noexcept {
    return specs_.size();
  }

 private:
  std::vector<AdapterSpec> specs_;
};
} // namespace mixspan::hardware
