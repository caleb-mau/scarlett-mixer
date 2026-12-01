#include "ControlService.hpp"
#include <iostream>
#include <string>

using mixspan::native::ControlService;
using mixspan::native::devicesJson;
namespace {
int selfTest() {
  ControlService service;
  if (service.execute("PING").find("\"ok\":true") == std::string::npos) return 1;
  if (service.execute("SEND Game Broadcast 0.5").find("\"ok\":true") ==
      std::string::npos) return 2;
  if (service.execute("SEND Chat ChatMic 1").find("\"ok\":false") ==
      std::string::npos) return 3;
  if (service.execute("SOURCE_GAIN Mic - 0.7").find("\"ok\":true") ==
      std::string::npos) return 4;
  if (service.execute("SOURCE_MUTE Mic - 1").find("\"ok\":true") ==
      std::string::npos) return 5;
  if (service.execute("BUS_GAIN - Broadcast 0.6").find("\"ok\":true") ==
      std::string::npos) return 6;
  if (service.state().find("\"processingActive\":false") == std::string::npos) return 7;
  if (service.execute("MONITOR_START 999 999 0").find(R"("ok":false)") ==
      std::string::npos) return 8;
  if (service.execute("MONITOR_STOP").find(R"("ok":true)") ==
      std::string::npos) return 9;
  std::cout << "{\"ok\":true,\"selfTest\":\"passed\",\"note\":\"No live PCM output\"}\n";
  return 0;
}
}  // namespace

int main(int argc, char **argv) {
  if (argc != 2) {
    std::cerr << "usage: mixspan-audio-host --list|--stream-devices|--serve|--self-test\n";
    return 2;
  }
  const std::string mode = argv[1];
  if (mode == "--list") {
    std::cout << devicesJson() << '\n';
    return 0;
  }
  if (mode == "--stream-devices") {
    ControlService service;
    std::cout << service.streamDevices() << '\n';
    return 0;
  }
  if (mode == "--self-test") return selfTest();
  if (mode != "--serve") return 2;

  ControlService service;
  std::string line;
  while (std::getline(std::cin, line)) {
    if (line.size() > 2048) {
      std::cout << "{\"ok\":false,\"error\":\"Command too long\"}" << std::endl;
      continue;
    }
    const auto reply = service.execute(line);
    std::cout << reply << std::endl;
    if (line == "QUIT") break;
  }
  return 0;
}
