#pragma once
#include <memory>
#include <string>

namespace mixspan::native {
std::string devicesJson();

// Control plane for C++ MatrixEngine. The process owns one instance;
// no render callbacks, device driver I/O or network sockets live here.
class ControlService {
 public:
  ControlService();
  ~ControlService();
  ControlService(const ControlService&) = delete;
  ControlService& operator=(const ControlService&) = delete;
  std::string state() const;
  std::string streamDevices();
  std::string execute(const std::string& request);
 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};
}  // namespace mixspan::native
