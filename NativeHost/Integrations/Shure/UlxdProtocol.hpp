#pragma once

// Original, read-only parsing primitives for Shure ULX-D TCP control reports.
// Shure publishes third-party command strings (receiver TCP port 2202).
// This does not open a socket, change RF parameters, or claim hardware support.
#include <cctype>
#include <cstddef>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace mixspan::integrations::shure {

struct Report {
  std::optional<unsigned> channel;
  std::string parameter;
  std::string value;
};

// The only command this integration currently offers is a non-mutating
// identity query. No SET, ENCRYPTION, channel/mute, RF or firmware operations.
inline std::string_view identityQuery() noexcept {
  return "< GET MODEL >";
}

class UlxdFrameParser {
 public:
  // Feed on the control thread, never from a real-time PCM callback.
  // Arbitrary TCP chunk boundaries are handled with bounded memory.
  std::vector<Report> feed(std::string_view chunk) {
    std::vector<Report> reports;
    if (chunk.size() > kMaxBuffered || buffer_.size() + chunk.size() > kMaxBuffered) {
      buffer_.clear();
      return reports;
    }
    buffer_.append(chunk);
    while (true) {
      const auto start = buffer_.find('<');
      if (start == std::string::npos) {
        buffer_.clear();
        break;
      }
      if (start) buffer_.erase(0, start);
      const auto end = buffer_.find('>');
      if (end == std::string::npos) break;
      if (end < kMaxFrame) {
        if (auto report = parse(std::string_view(buffer_).substr(1, end-1)))
          reports.push_back(std::move(*report));
      }
      buffer_.erase(0,end+1);
    }
    return reports;
  }
 private:
  static constexpr std::size_t kMaxFrame = 512;
  static constexpr std::size_t kMaxBuffered = 4096;
  std::string buffer_;

  static std::string_view trim(std::string_view value) noexcept {
    while (!value.empty() && (value.front() == ' ' || value.front() == '\r' ||
            value.front() == '\n' || value.front() == '\t')) value.remove_prefix(1);
    while (!value.empty() && (value.back() == ' ' || value.back() == '\r' ||
            value.back() == '\n' || value.back() == '\t')) value.remove_suffix(1);
    return value;
  }

  static std::optional<Report> parse(std::string_view frame) {
    frame = trim(frame);
    if (!frame.starts_with("REP ")) return std::nullopt;
    frame.remove_prefix(4);
    Report report;
    // ULX-D supports device-wide REP MODEL and per-channel REP x PARAM.
    if (frame.size() >= 2 && frame[0] >= '0' && frame[0] <= '9' &&
        frame[1] == ' ') {
      if (frame[0] > '4') return std::nullopt;
      report.channel = static_cast<unsigned>(frame[0] - '0');
      frame.remove_prefix(2);
    }
    const auto sep = frame.find(' ');
    if (sep == std::string_view::npos) return std::nullopt;
    const auto key = frame.substr(0, sep);
    if (key.empty() || key.size() > 48) return std::nullopt;
    for (const char c : key) {
      if (!(c >= 'A' && c <= 'Z') && c != '_' &&
          !(c >= '0' && c <= '9')) return std::nullopt;
    }
    auto value = trim(frame.substr(sep+1));
    if (value.size() >= 2 && value.front() == '{' && value.back() == '}') {
      value.remove_prefix(1);
      value.remove_suffix(1);
    }
    if (value.empty() || value.size() > 400) return std::nullopt;
    for (unsigned char c : value) {
      if (c < 32 || c == 127) return std::nullopt;
    }
    report.parameter = std::string(key);
    report.value = std::string(value);
    return report;
  }
};
} // namespace mixspan::integrations::shure
