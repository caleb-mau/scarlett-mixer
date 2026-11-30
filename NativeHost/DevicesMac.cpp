#include "DeviceInventory.hpp"
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>
namespace mixspan {
namespace {
std::string textProperty(AudioObjectID id, AudioObjectPropertySelector selector){
  const AudioObjectPropertyAddress property{selector,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
  CFStringRef value=nullptr;
  UInt32 length=sizeof(value);
  if(AudioObjectGetPropertyData(id,&property,0,nullptr,&length,&value)!=noErr||!value)return {};
  CFIndex maxLength=CFStringGetMaximumSizeForEncoding(CFStringGetLength(value),kCFStringEncodingUTF8)+1;
  std::string result(static_cast<std::size_t>(maxLength),'\0');
  if(CFStringGetCString(value,result.data(),maxLength,kCFStringEncodingUTF8)){
    result.resize(std::char_traits<char>::length(result.c_str()));
  }else result.clear();
  CFRelease(value);
  return result;
}
unsigned channels(AudioDeviceID device,AudioObjectPropertyScope scope){
  const AudioObjectPropertyAddress property{kAudioDevicePropertyStreamConfiguration,scope,kAudioObjectPropertyElementMain};
  UInt32 size=0;
  if(AudioObjectGetPropertyDataSize(device,&property,0,nullptr,&size)!=noErr||
      size<sizeof(AudioBufferList))return 0;
  std::vector<std::byte> data(size);
  if(AudioObjectGetPropertyData(device,&property,0,nullptr,&size,data.data())!=noErr)return 0;
  const auto *buffers=reinterpret_cast<const AudioBufferList*>(data.data());
  const unsigned maxBuffers=(size - offsetof(AudioBufferList,mBuffers))/sizeof(AudioBuffer);
  if(buffers->mNumberBuffers>maxBuffers)return 0;
  unsigned result=0;
  for(UInt32 i=0;i<buffers->mNumberBuffers;++i)result+=buffers->mBuffers[i].mNumberChannels;
  return result;
}
AudioObjectID defaultDevice(AudioObjectPropertySelector selector){
  const AudioObjectPropertyAddress property{selector,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
  AudioObjectID device=kAudioObjectUnknown;
  UInt32 size=sizeof(device);
  if(AudioObjectGetPropertyData(kAudioObjectSystemObject,&property,0,nullptr,&size,&device)!=noErr)return kAudioObjectUnknown;
  return device;
}
}
std::vector<AudioDevice> enumerateAudioDevices(){
  std::vector<AudioDevice> out;
  const AudioObjectPropertyAddress address{kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
  UInt32 bytes=0;
  if(AudioObjectGetPropertyDataSize(kAudioObjectSystemObject,&address,0,nullptr,&bytes)!=noErr)return out;
  const auto count=bytes/sizeof(AudioDeviceID);
  std::vector<AudioDeviceID> devices(count);
  if(AudioObjectGetPropertyData(kAudioObjectSystemObject,&address,0,nullptr,&bytes,devices.data())!=noErr)return out;
  const auto inputDefault=defaultDevice(kAudioHardwarePropertyDefaultInputDevice);
  const auto outputDefault=defaultDevice(kAudioHardwarePropertyDefaultOutputDevice);
  for(const auto id:devices){
    AudioDevice device;
    device.id=textProperty(id,kAudioDevicePropertyDeviceUID);
    device.name=textProperty(id,kAudioObjectPropertyName);
    device.backend="coreaudio";
    device.inputChannels=channels(id,kAudioDevicePropertyScopeInput);
    device.outputChannels=channels(id,kAudioDevicePropertyScopeOutput);
    device.defaultInput=id==inputDefault;
    device.defaultOutput=id==outputDefault;
    const AudioObjectPropertyAddress rateProperty{kAudioDevicePropertyNominalSampleRate,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    Float64 rate=0;
    UInt32 size=sizeof(rate);
    if(AudioObjectGetPropertyData(id,&rateProperty,0,nullptr,&size,&rate)==noErr)
      device.nominalSampleRate=rate;
    if(!device.name.empty()&&(device.inputChannels||device.outputChannels))out.emplace_back(std::move(device));
  }
  std::sort(out.begin(),out.end(),[](const auto&a,const auto&b){return a.name<b.name;});
  return out;
}
}
