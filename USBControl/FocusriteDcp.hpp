#pragma once
// Independently implemented offline protocol model based on verified
// Focusrite Control 2 macOS host observations. No USB transports, drivers,
// firmware writes, resets, or vendor binary content are included.
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <span>
#include <stdexcept>
#include <vector>

namespace mixspan::focusrite {
enum class Command : std::uint32_t {
    peakCapabilities   = 0x1000,
    readPeaks          = 0x1001,
    readMixer          = 0x2001,
    routingCapabilities= 0x3000,
    readRoutes         = 0x3001,
    writeRoutes        = 0x3002,
    flashCapabilities  = 0x4000,
    flashSegmentInfo   = 0x4001,
    flashErase         = 0x4002,
    flashEraseProgress = 0x4003,
    flashProgram       = 0x4004,
    flashRead          = 0x4005,
    flashCrc           = 0x4006,
};

constexpr std::uint32_t commandId(std::uint16_t category,
                                  std::uint16_t index) noexcept {
    return (static_cast<std::uint32_t>(category & 0x0fff) << 12) |
           static_cast<std::uint32_t>(index & 0x0fff);
}

constexpr bool isMutatingCommand(Command command) noexcept {
    switch (command) {
    case Command::writeRoutes:
    case Command::flashErase:
    case Command::flashProgram:
        return true;
    default:
        return false;
    }
}

constexpr bool isKnownCommand(Command command) noexcept {
    switch (command) {
    case Command::peakCapabilities:
    case Command::readPeaks:
    case Command::readMixer:
    case Command::routingCapabilities:
    case Command::readRoutes:
    case Command::writeRoutes:
    case Command::flashCapabilities:
    case Command::flashSegmentInfo:
    case Command::flashErase:
    case Command::flashEraseProgress:
    case Command::flashProgram:
    case Command::flashRead:
    case Command::flashCrc:
        return true;
    }
    return false;
}

constexpr bool isPermittedReadCommand(Command command) noexcept {
    return isKnownCommand(command) && !isMutatingCommand(command);
}

constexpr std::size_t kHeaderBytes = 16;
constexpr std::uint32_t kTools13Magic = 0x00ff51de;

inline void put16(std::span<std::uint8_t> bytes, std::size_t offset,
                  std::uint16_t value) {
    bytes[offset] = static_cast<std::uint8_t>(value);
    bytes[offset + 1] = static_cast<std::uint8_t>(value >> 8);
}
inline void put32(std::span<std::uint8_t> bytes, std::size_t offset,
                  std::uint32_t value) {
    for (unsigned shift = 0; shift < 32; shift += 8) {
        bytes[offset + shift / 8] = static_cast<std::uint8_t>(value >> shift);
    }
}
inline std::uint16_t get16(std::span<const std::uint8_t> bytes,
                          std::size_t offset) {
    return static_cast<std::uint16_t>(
        bytes[offset] | static_cast<unsigned>(bytes[offset + 1]) << 8);
}
inline std::uint32_t get32(std::span<const std::uint8_t> bytes,
                          std::size_t offset) {
    std::uint32_t result = 0;
    for (unsigned i = 0; i < 4; ++i) {
        result |= static_cast<std::uint32_t>(bytes[offset + i]) << (8 * i);
    }
    return result;
}

// The firmware-read command accepts exactly three little-endian uint32
// fields: segment, byte offset, requested byte count.
inline std::array<std::uint8_t, 12> makeFlashReadPayload(
    std::uint32_t segment, std::uint32_t offset, std::uint32_t count) {
    if (count == 0) {
        throw std::invalid_argument("flash read count must be nonzero");
    }
    std::array<std::uint8_t, 12> result{};
    put32(result, 0, segment);
    put32(result, 4, offset);
    put32(result, 8, count);
    return result;
}

struct FlashReadChunk {
    std::uint32_t segment = 0;
    std::uint32_t byteOffset = 0;
    std::uint32_t byteCount = 0;
};

// Build a bounded read-only schedule, not a USB operation. It is essential
// for the caller to validate actual segment sizes and device capabilities.
inline std::vector<FlashReadChunk> makeFlashReadPlan(
    std::uint32_t segment, std::uint32_t totalBytes,
    std::uint32_t maximumChunkBytes) {
    constexpr std::uint32_t kSafetyLimit = 16u * 1024u * 1024u;
    if (totalBytes == 0 || totalBytes > kSafetyLimit) {
        throw std::invalid_argument("flash read length outside safe bounds");
    }
    if (maximumChunkBytes == 0 || maximumChunkBytes > 1024u) {
        throw std::invalid_argument("flash read chunk must be 1..1024 bytes");
    }
    std::vector<FlashReadChunk> plan;
    plan.reserve((totalBytes + maximumChunkBytes - 1) / maximumChunkBytes);
    std::uint32_t offset = 0;
    while (offset < totalBytes) {
        const auto count = std::min(maximumChunkBytes, totalBytes - offset);
        plan.push_back(FlashReadChunk{segment, offset, count});
        offset += count;
    }
    return plan;
}

struct DcpRequest {
    Command command;
    std::uint16_t sequence;
    std::span<const std::uint8_t> payload{};
    std::uint8_t chunksRemaining = 0;
};

// Offline representation only. No API in this module transmits the result.
// Explicit allow-list prevents accidental mutation while exploring firmware.
inline std::vector<std::uint8_t> encodeReadOnlyRequest(
    const DcpRequest& request) {
    if (!isPermittedReadCommand(request.command)) {
        throw std::invalid_argument("unknown or mutating DCP command rejected");
    }
    if (request.payload.size() > 0xffff) {
        throw std::length_error("DCP payload exceeds 16-bit length");
    }
    std::vector<std::uint8_t> bytes(kHeaderBytes + request.payload.size(), 0);
    put32(bytes, 0, static_cast<std::uint32_t>(request.command));
    put16(bytes, 4, static_cast<std::uint16_t>(request.payload.size()));
    put16(bytes, 6, request.sequence);
    bytes[12] = request.chunksRemaining;
    for (std::size_t i = 0; i < request.payload.size(); ++i) {
        bytes[kHeaderBytes + i] = request.payload[i];
    }
    return bytes;
}

struct DcpReply {
    std::uint32_t command = 0;
    std::uint16_t size = 0;
    std::uint16_t sequence = 0;
    std::uint32_t deviceError = 0;
};

// Parse the host-visible 16-byte response header. Returns no result for a
// truncated payload or a mismatched declared length.
inline std::optional<DcpReply> decodeReplyHeader(
    std::span<const std::uint8_t> bytes) {
    if (bytes.size() < kHeaderBytes) {
        return std::nullopt;
    }
    DcpReply result{
        get32(bytes, 0), get16(bytes, 4), get16(bytes, 6), get32(bytes, 8)
    };
    if (result.size != bytes.size() - kHeaderBytes) {
        return std::nullopt;
    }
    return result;
}
inline bool matchesRequest(const DcpReply& reply, const DcpRequest& request) {
    return reply.command == static_cast<std::uint32_t>(request.command) &&
           reply.sequence == request.sequence && reply.deviceError == 0;
}

constexpr std::uint8_t reverseByte(std::uint8_t b) noexcept {
    b = static_cast<std::uint8_t>((b & 0xF0u) >> 4 | (b & 0x0Fu) << 4);
    b = static_cast<std::uint8_t>((b & 0xCCu) >> 2 | (b & 0x33u) << 2);
    return static_cast<std::uint8_t>((b & 0xAAu) >> 1 | (b & 0x55u) << 1);
}
inline std::uint32_t getXmosEncodedWord(std::span<const std::uint8_t> bytes,
                                        std::size_t offset) {
    std::uint32_t word = 0;
    for (unsigned i = 0; i < 4; ++i) {
        word |= static_cast<std::uint32_t>(reverseByte(bytes[offset + i]))
                << (i * 8);
    }
    return word;
}

struct XmosTools13Header {
    std::uint32_t imageVersion = 0;
    std::uint32_t declaredLength = 0;
    std::size_t partitionLength = 0;
    std::size_t trailingBytes() const noexcept {
        return partitionLength - declaredLength;
    }
};
// Do not assume the entire image is unencrypted executable code.
// Only decode the verified header words, not arbitrary payload bytes.
inline std::optional<XmosTools13Header> decodeTools13Header(
    std::span<const std::uint8_t> partition) {
    if (partition.size() < 28 ||
        getXmosEncodedWord(partition, 0) != kTools13Magic) {
        return std::nullopt;
    }
    const auto version = getXmosEncodedWord(partition, 20);
    const auto length = getXmosEncodedWord(partition, 24);
    if (length < 28 || length > partition.size()) {
        return std::nullopt;
    }
    return XmosTools13Header{version, length, partition.size()};
}
} // namespace mixspan::focusrite
