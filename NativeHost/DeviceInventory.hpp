#pragma once
#include <string>
#include <vector>
namespace mixspan {
struct AudioDevice {
  std::string id;
  std::string name;
  std::string backend;
  unsigned inputChannels=0;
  unsigned outputChannels=0;
  double nominalSampleRate=0.0;
  bool defaultInput=false;
  bool defaultOutput=false;
};
// Reads host OS audio endpoint inventory. Does not claim USB, capture audio,
// configure hardware or modify firmware.
std::vector<AudioDevice> enumerateAudioDevices();
}
