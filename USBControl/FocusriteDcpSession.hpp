#pragma once

// Independently reconstructed, read-only host-side Focusrite DCP session.
// This is an interoperable model of observed packet behavior, NOT original
// Focusrite application source. It never opens a USB device by itself.
#include "FocusriteDcp.hpp"

#include <cstdint>
#include <functional>
#include <limits>
#include <span>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace mixspan::focusrite {

// The transport owns platform-specific USB control transfers, device ACKs,
// interface claims, and timeouts. This abstraction has no implementation
// which talks to hardware, so tests remain fully offline.
class IFrameExchange {
public:
    virtual ~IFrameExchange() = default;
    virtual std::vector<std::uint8_t> exchange(
        std::span<const std::uint8_t> framedRequest,
        std::size_t expectedPayloadBytes) = 0;
};

class ReadOnlyDcpSession final {
public:
    explicit ReadOnlyDcpSession(IFrameExchange& transport,
                                std::uint16_t initialSequence = 1)
        : transport_(transport), nextSequence_(initialSequence) {}

    std::vector<std::uint8_t> read(Command command,
                                   std::span<const std::uint8_t> requestPayload,
                                   std::size_t expectedPayloadBytes) {
        if (!isPermittedReadCommand(command)) {
            throw std::invalid_argument("DCP command not on the read-only allowlist");
        }
        if (expectedPayloadBytes > std::numeric_limits<std::uint16_t>::max()) {
            throw std::length_error("DCP reply exceeds 16-bit frame length");
        }

        // A failed exchange consumes the allocated sequence. We must never
        // silently reuse a possibly transmitted sequence when retrying.
        const std::uint16_t sequence = nextSequence_++;
        const DcpRequest request{command, sequence, requestPayload};
        const auto encoded = encodeReadOnlyRequest(request);
        const auto rawReply = transport_.exchange(encoded, expectedPayloadBytes);
        if (rawReply.size() != kHeaderBytes + expectedPayloadBytes) {
            throw std::runtime_error("incorrect DCP response frame length");
        }
        const auto parsed = decodeReplyHeader(rawReply);
        if (!parsed) {
            throw std::runtime_error("invalid DCP reply header or declared size");
        }
        if (parsed->deviceError != 0) {
            throw std::runtime_error("DCP device reported an error");
        }
        if (!matchesRequest(*parsed, request)) {
            throw std::runtime_error("DCP response opcode or sequence mismatch");
        }
        if (get32(rawReply, 12) != 0) {
            throw std::runtime_error("unexpected DCP response reserved bytes");
        }
        return {rawReply.begin() + static_cast<std::ptrdiff_t>(kHeaderBytes),
                rawReply.end()};
    }

    [[nodiscard]] std::uint16_t nextSequence() const noexcept {
        return nextSequence_;
    }

private:
    IFrameExchange& transport_;
    std::uint16_t nextSequence_;
};

// Rebuilds the observable DeviceBase::downloadNvm read path from verified
// category/index 4/5 and the 12-byte segment/offset/count layout.
// No erase/program/reset commands exist anywhere in this class.
class ReadOnlyNvmReader final {
public:
    explicit ReadOnlyNvmReader(ReadOnlyDcpSession& session)
        : session_(session) {}

    std::vector<std::uint8_t> downloadSegment(
        std::uint32_t segment, std::uint32_t requestedBytes,
        std::uint32_t chunkBytes = 1024) {
        const auto plan = makeFlashReadPlan(segment, requestedBytes, chunkBytes);
        std::vector<std::uint8_t> firmware;
        firmware.reserve(requestedBytes);
        for (const auto& chunk : plan) {
            const auto payload = makeFlashReadPayload(
                chunk.segment, chunk.byteOffset, chunk.byteCount);
            const auto reply = session_.read(
                Command::flashRead, payload, chunk.byteCount);
            firmware.insert(firmware.end(), reply.begin(), reply.end());
        }
        if (firmware.size() != requestedBytes) {
            throw std::runtime_error("incomplete NVM segment read");
        }
        return firmware;
    }

private:
    ReadOnlyDcpSession& session_;
};
} // namespace mixspan::focusrite
