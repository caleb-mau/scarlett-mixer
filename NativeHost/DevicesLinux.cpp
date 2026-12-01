#include "DeviceInventory.hpp"
#include <fstream>
#include <regex>
#include <string>
#include <vector>
namespace mixspan {
std::vector<AudioDevice> enumerateAudioDevices(){
  std::vector<AudioDevice> out;
  std::ifstream cards("/proc/asound/cards");
  if(!cards)return out;
  const std::regex pattern(R"(^\s*(\d+)\s+\[([^\]]+)\]:\s*(.*)$)");
  std::string line;
  while(std::getline(cards,line)){
    std::smatch m;
    if(!std::regex_search(line,m,pattern))continue;
    AudioDevice device;
    device.id="alsa:card:"+m[1].str()+":"+m[2].str();
    device.name=m[3].str().empty()?m[2].str():m[3].str();
    device.backend="alsa-discovery";
    // Channel counts, supported rates and defaults must be queried from a
    // real ALSA/PipeWire stream. Zero means unknown, not unsupported.
    out.emplace_back(std::move(device));
  }
  return out;
}
}
