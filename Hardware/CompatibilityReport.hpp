#pragma once
#include "DeviceAdapter.hpp"

namespace mixspan::hardware {

// Explicit allowlist for a user-reviewed compatibility request.
// No local identifiers, user-defined names, or unverified control flags.
struct CompatibilityReport {
  unsigned schemaVersion = 1;
  std::uint16_t vendorId = 0;
  std::uint16_t productId = 0;
  std::uint32_t firmwareVersion = 0;
  unsigned inputChannels = 0;
  unsigned outputChannels = 0;
};

inline CompatibilityReport makeCompatibilityReport(
    const scarlett::hardware::DeviceDescriptor& device) noexcept {
  return {1, device.vendorId, device.productId, device.firmwareVersion,
          device.inputChannels, device.outputChannels};
}

// Numeric fields only: no escaping of device-supplied strings is needed.
inline std::string compatibilityReportJson(const CompatibilityReport& report) {
  return "{\"schemaVersion\":" + std::to_string(report.schemaVersion) +
         ",\"vendorId\":" + std::to_string(report.vendorId) +
         ",\"productId\":" + std::to_string(report.productId) +
         ",\"firmwareVersion\":" + std::to_string(report.firmwareVersion) +
         ",\"inputChannels\":" + std::to_string(report.inputChannels) +
         ",\"outputChannels\":" + std::to_string(report.outputChannels) + "}";
}
} // namespace mixspan::hardware
