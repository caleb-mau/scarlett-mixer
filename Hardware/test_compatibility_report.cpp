#include "CompatibilityReport.hpp"
#include <cassert>
#include <iostream>

int main() {
  scarlett::hardware::DeviceDescriptor device;
  device.stableId = "PRIVATE-SERIAL";
  device.displayName = "PRIVATE-NAME";
  device.vendorId = 0x1235;
  device.productId = 0x8218;
  device.firmwareVersion = 2452;
  device.inputChannels = 2;
  device.outputChannels = 2;
  device.capabilities = ~0ULL;
  device.sampleRates = {48000};
  using namespace mixspan::hardware;
  const auto json = compatibilityReportJson(makeCompatibilityReport(device));
  assert(json == "{\"schemaVersion\":1,\"vendorId\":4661,\"productId\":33304,"
                 "\"firmwareVersion\":2452,\"inputChannels\":2,\"outputChannels\":2}");
  device.stableId = "another-id";
  device.displayName = "another-name";
  device.capabilities = 0;
  assert(json == compatibilityReportJson(makeCompatibilityReport(device)));
  const auto unknown = compatibilityReportJson(makeCompatibilityReport({}));
  assert(unknown == "{\"schemaVersion\":1,\"vendorId\":0,\"productId\":0,"
                    "\"firmwareVersion\":0,\"inputChannels\":0,\"outputChannels\":0}");
  std::cout << "MIXSPAN_COMPATIBILITY_REPORT_OK\n";
}
