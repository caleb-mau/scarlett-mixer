#pragma once
// OADC draft 0.1 reference frame codec.
// Standalone C++20, NOT an established USB-IF/AES70 protocol.
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstddef>
#include <span>
#include <stdexcept>
#include <vector>
#include <optional>

namespace oadc {
constexpr std::size_t headerBytes = 16;
constexpr std::size_t maxPayloadBytes = 4096;
constexpr std::uint8_t major = 1;
constexpr std::uint8_t minor = 0;

enum class Operation : std::uint8_t {
    hello = 1,
    manifestGet = 2,
    controlRead = 3,
    controlSet = 4,
    subscribe = 5,
    event = 6,
    error = 7
};

constexpr bool isKnownOperation(Operation op) noexcept {
    switch (op) {
    case Operation::hello:
    case Operation::manifestGet:
    case Operation::controlRead:
    case Operation::controlSet:
    case Operation::subscribe:
    case Operation::event:
    case Operation::error:
        return true;
    }
    return false;
}
inline void write32(std::span<std::uint8_t> bytes, std::size_t pos,
                    std::uint32_t value) {
    for (unsigned i = 0; i < 4; ++i)
        bytes[pos + i] = static_cast<std::uint8_t>(value >> (i * 8));
}
inline std::uint32_t read32(std::span<const std::uint8_t> bytes,
                           std::size_t pos) {
    std::uint32_t value = 0;
    for (unsigned i = 0; i < 4; ++i)
        value |= static_cast<std::uint32_t>(bytes[pos + i]) << (i * 8);
    return value;
}

struct Frame {
    Operation operation = Operation::hello;
    std::uint32_t sequence = 0;
    std::vector<std::uint8_t> jsonPayload;
};

inline std::vector<std::uint8_t> encode(const Frame& frame) {
    if (!isKnownOperation(frame.operation))
        throw std::invalid_argument("unknown OADC operation");
    if (frame.jsonPayload.size() > maxPayloadBytes)
        throw std::length_error("OADC payload limit exceeded");
    if (frame.sequence == 0 &&
        frame.operation != Operation::event)
        throw std::invalid_argument("OADC request sequence must be nonzero");

    std::vector<std::uint8_t> buffer(headerBytes + frame.jsonPayload.size(), 0);
    buffer[0] = 'O'; buffer[1] = 'A';
    buffer[2] = 'D'; buffer[3] = 'C';
    buffer[4] = major;
    buffer[5] = minor;
    buffer[6] = static_cast<std::uint8_t>(frame.operation);
    buffer[7] = 0;
    write32(buffer, 8, frame.sequence);
    write32(buffer, 12, static_cast<std::uint32_t>(frame.jsonPayload.size()));
    std::copy(frame.jsonPayload.begin(), frame.jsonPayload.end(),
              buffer.begin() + static_cast<std::ptrdiff_t>(headerBytes));
    return buffer;
}

// Parses only the envelope. Full UTF-8, JSON and property schema checks
// MUST be performed by the caller before acting on the decoded payload.
inline std::optional<Frame> decode(std::span<const std::uint8_t> buffer) {
    if (buffer.size() < headerBytes || buffer.size() > headerBytes + maxPayloadBytes)
        return std::nullopt;
    if (buffer[0] != 'O' || buffer[1] != 'A' ||
        buffer[2] != 'D' || buffer[3] != 'C' ||
        buffer[4] != major || buffer[5] > minor || buffer[7] != 0)
        return std::nullopt;
    const auto operation = static_cast<Operation>(buffer[6]);
    if (!isKnownOperation(operation)) return std::nullopt;
    const auto sequence = read32(buffer, 8);
    const auto length = read32(buffer, 12);
    if (sequence == 0 && operation != Operation::event)
        return std::nullopt;
    if (length > maxPayloadBytes ||
        length != buffer.size() - headerBytes)
        return std::nullopt;
    return Frame{
        operation, sequence,
        std::vector<std::uint8_t>(
            buffer.begin() + static_cast<std::ptrdiff_t>(headerBytes),
            buffer.end())};
}
} // namespace oadc
