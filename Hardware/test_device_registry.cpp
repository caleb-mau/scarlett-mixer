#ifdef NDEBUG
#undef NDEBUG
#endif
#include "DeviceAdapterRegistry.hpp"

#include <cassert>
#include <cstdint>
#include <iostream>
#include <memory>

using namespace scarlett::hardware;
using namespace mixspan::hardware;

class MockSoloControl final : public DeviceControl {
 public:
  explicit MockSoloControl(DeviceDescriptor device) : data_(std::move(device)) {
    data_.controller=DriverFamily::scarlett2;
    data_.capabilities=flag(Capability::capture)|
        flag(Capability::playback)|
        flag(Capability::hardwareMonitor);
  }
  DeviceDescriptor describe()const override{return data_;}
  Result open()override{++opened_;return Result::ok;}
  void close()noexcept override{}
  Result readControl(Capability c,unsigned channel,float& value)override{
    if(c!=Capability::hardwareMonitor||channel!=0)return Result::unsupported;
    value=0.0f;return Result::ok;
  }
  Result setControl(Capability,unsigned,float)override{
    return Result::unsupported; // No dangerous simulated firmware writes.
  }
  unsigned opened()const noexcept{return opened_;}
 private:
  DeviceDescriptor data_;
  unsigned opened_=0;
};

int main(){
  DeviceAdapterRegistry registry;

  DeviceDescriptor unknown;
  unknown.stableId="ephemeral-os-uid";
  unknown.displayName="Class Compliant USB Audio Device";
  unknown.controller=DriverFamily::genericCoreAudio;
  unknown.inputChannels=2;
  unknown.outputChannels=2;
  unknown.capabilities=flag(Capability::phantomPower)|
                       flag(Capability::inputGain); // Untrusted input ignored.
  auto generic=registry.resolve(unknown);
  const auto genericInfo=generic->describe();
  assert(genericInfo.has(Capability::capture));
  assert(genericInfo.has(Capability::playback));
  assert(!genericInfo.has(Capability::phantomPower));
  assert(!genericInfo.has(Capability::inputGain));
  assert(generic->open()==Result::ok);
  float raw=0;
  assert(generic->readControl(Capability::phantomPower,0,raw)==Result::unsupported);
  assert(generic->setControl(Capability::phantomPower,0,1)==Result::unsupported);

  AdapterSpec supported;
  supported.vendorId=0x1235;
  supported.productId=0x8218;
  supported.minFirmware=2452;
  supported.maxFirmware=2452;
  supported.family=DriverFamily::scarlett2;
  supported.create=[](const DeviceDescriptor &device){
    return std::make_unique<MockSoloControl>(device);
  };
  assert(registry.registerAdapter(supported));
  assert(registry.registeredAdapters()==1);
  assert(!registry.registerAdapter(supported)); // Duplicate interval rejected.
  AdapterSpec overlap=supported;
  overlap.minFirmware=2400;
  overlap.maxFirmware=2500;
  assert(!registry.registerAdapter(overlap));

  DeviceDescriptor solo=unknown;
  solo.displayName="Scarlett Solo 4th Gen";
  solo.vendorId=0x1235;
  solo.productId=0x8218;
  solo.firmwareVersion=2452;
  auto recognized=registry.resolve(solo);
  const auto recognizedInfo=recognized->describe();
  assert(recognizedInfo.controller==DriverFamily::scarlett2);
  assert(recognizedInfo.has(Capability::hardwareMonitor));
  assert(recognized->readControl(Capability::hardwareMonitor,0,raw)==Result::ok);
  assert(recognized->setControl(Capability::phantomPower,0,1)==Result::unsupported);

  // Firmware 2417 and unknown firmware must use safe OS audio only, not
  // assume offsets/control mappings from another revision.
  solo.firmwareVersion=2417;
  auto older=registry.resolve(solo);
  assert(!older->describe().has(Capability::hardwareMonitor));
  assert(older->describe().has(Capability::capture));
  solo.firmwareVersion=0;
  assert(!registry.resolve(solo)->describe().has(Capability::hardwareMonitor));
  solo.firmwareVersion=2452;
  solo.productId=0x9999;
  assert(!registry.resolve(solo)->describe().has(Capability::hardwareMonitor));

  std::cout << "MIXSPAN_DEVICE_ADAPTER_REGISTRY_OK"
               " generic=pass firmware-guard=pass capabilities=pass\n";
}
