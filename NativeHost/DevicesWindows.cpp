#include "DeviceInventory.hpp"
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <functiondiscoverykeys_devpkey.h>
#include <propvarutil.h>
#include <string>
#include <vector>
namespace mixspan {
namespace {
std::string utf8(const wchar_t *s){
  if(!s)return {};
  const int n=WideCharToMultiByte(CP_UTF8,0,s,-1,nullptr,0,nullptr,nullptr);
  if(n<2)return {};
  std::string value(static_cast<std::size_t>(n),'\0');
  WideCharToMultiByte(CP_UTF8,0,s,-1,value.data(),n,nullptr,nullptr);
  value.pop_back();
  return value;
}
}
std::vector<AudioDevice> enumerateAudioDevices(){
  std::vector<AudioDevice> out;
  const HRESULT init=CoInitializeEx(nullptr,COINIT_MULTITHREADED);
  if(FAILED(init)&&init!=RPC_E_CHANGED_MODE)return out;
  IMMDeviceEnumerator *enumerator=nullptr;
  HRESULT hr=CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_ALL,
                              __uuidof(IMMDeviceEnumerator),reinterpret_cast<void**>(&enumerator));
  if(SUCCEEDED(hr)){
    for(const auto flow:{eCapture,eRender}){
      IMMDeviceCollection *collection=nullptr;
      if(FAILED(enumerator->EnumAudioEndpoints(flow,DEVICE_STATE_ACTIVE,&collection)))continue;
      UINT count=0;
      collection->GetCount(&count);
      for(UINT i=0;i<count;++i){
        IMMDevice *endpoint=nullptr;
        if(FAILED(collection->Item(i,&endpoint)))continue;
        AudioDevice device;
        LPWSTR uid=nullptr;
        if(SUCCEEDED(endpoint->GetId(&uid))){device.id=utf8(uid);CoTaskMemFree(uid);}
        IPropertyStore *props=nullptr;
        if(SUCCEEDED(endpoint->OpenPropertyStore(STGM_READ,&props))){
          PROPVARIANT p;PropVariantInit(&p);
          if(SUCCEEDED(props->GetValue(PKEY_Device_FriendlyName,&p))&&p.vt==VT_LPWSTR)device.name=utf8(p.pwszVal);
          PropVariantClear(&p);
          props->Release();
        }
        IAudioClient *client=nullptr;
        if(SUCCEEDED(endpoint->Activate(__uuidof(IAudioClient),CLSCTX_ALL,nullptr,
                                        reinterpret_cast<void**>(&client)))){
          WAVEFORMATEX *format=nullptr;
          if(SUCCEEDED(client->GetMixFormat(&format))&&format){
            device.nominalSampleRate=format->nSamplesPerSec;
            if(flow==eCapture)device.inputChannels=format->nChannels;
            else device.outputChannels=format->nChannels;
            CoTaskMemFree(format);
          }
          client->Release();
        }
        IMMDevice *preferred=nullptr;
        if(SUCCEEDED(enumerator->GetDefaultAudioEndpoint(flow,eMultimedia,&preferred))){
          LPWSTR preferredId=nullptr;
          if(SUCCEEDED(preferred->GetId(&preferredId))){
            if(device.id==utf8(preferredId)){
              if(flow==eCapture)device.defaultInput=true;
              else device.defaultOutput=true;
            }
            CoTaskMemFree(preferredId);
          }
          preferred->Release();
        }
        device.backend="wasapi";
        if(!device.name.empty())out.emplace_back(std::move(device));
        endpoint->Release();
      }
      collection->Release();
    }
    enumerator->Release();
  }
  if(init==S_OK||init==S_FALSE)CoUninitialize();
  return out;
}
}
