#include "FocusriteDcp.hpp"
#include <array>
#include <algorithm>
#include <fstream>
#include <iterator>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <stdexcept>
#include <vector>

using namespace mixspan::focusrite;

#define CHECK(condition) do { \
    if (!(condition)) { \
        std::fprintf(stderr, "FAIL %s:%d: %s\\n", __FILE__, __LINE__, #condition); \
        std::abort(); \
    } \
} while (false)

int main(int argc, char** argv) {
    static_assert(commandId(4, 5) == 0x4005);
    static_assert(commandId(3, 1) == 0x3001);
    static_assert(isMutatingCommand(Command::flashProgram));
    static_assert(isMutatingCommand(Command::flashErase));
    static_assert(!isMutatingCommand(Command::flashRead));
    static_assert(!isPermittedReadCommand(Command::writeRoutes));

    const auto payload = makeFlashReadPayload(1, 0, 1024);
    const std::array<std::uint8_t, 12> expectedPayload = {
        1, 0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0
    };
    CHECK(payload == expectedPayload);

    const auto plan = makeFlashReadPlan(1, 262144, 1024);
    CHECK(plan.size() == 256);
    CHECK(plan.front().segment == 1);
    CHECK(plan.front().byteOffset == 0);
    CHECK(plan.front().byteCount == 1024);
    CHECK(plan.back().byteOffset == 261120);
    CHECK(plan.back().byteCount == 1024);
    const auto partial = makeFlashReadPlan(1, 1030, 1024);
    CHECK(partial.size() == 2);
    CHECK(partial.back().byteOffset == 1024);
    CHECK(partial.back().byteCount == 6);
    bool rejectedOversize = false;
    try {
        [[maybe_unused]] auto planBad = makeFlashReadPlan(1, 262144, 2048);
    } catch (const std::invalid_argument&) {
        rejectedOversize = true;
    }
    CHECK(rejectedOversize);

    const DcpRequest request{Command::flashRead, 1, payload};
    const auto encoded = encodeReadOnlyRequest(request);
    const std::vector<std::uint8_t> expectedPacket = {
        5, 0x40, 0, 0, 12, 0, 1, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        1, 0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0
    };
    CHECK(encoded == expectedPacket);

    bool rejectedWrite = false;
    try {
        [[maybe_unused]] auto unsafe = encodeReadOnlyRequest(
            DcpRequest{Command::flashProgram, 2, payload});
    } catch (const std::invalid_argument&) {
        rejectedWrite = true;
    }
    CHECK(rejectedWrite);

    const std::array<std::uint8_t, 20> fakeReply = {
        5, 0x40, 0, 0, 4, 0, 1, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 11, 22, 33, 44
    };
    const auto reply = decodeReplyHeader(fakeReply);
    CHECK(reply.has_value());
    CHECK(reply->size == 4);
    CHECK(matchesRequest(*reply, request));
    auto invalidReply = fakeReply;
    invalidReply[7] = 2;
    CHECK(!matchesRequest(*decodeReplyHeader(invalidReply), request));
    invalidReply = fakeReply;
    invalidReply[4] = 7;
    CHECK(!decodeReplyHeader(invalidReply).has_value());
    CHECK(!decodeReplyHeader(std::span<const std::uint8_t>(fakeReply).first(8))
                .has_value());

    std::array<std::uint8_t, 128> xmos{};
    put32(xmos, 0, kTools13Magic);
    put32(xmos, 20, 1);
    put32(xmos, 24, 96);
    for (auto& byte : xmos) {
        byte = reverseByte(byte);
    }
    auto header = decodeTools13Header(xmos);
    CHECK(header.has_value());
    CHECK(header->imageVersion == 1);
    CHECK(header->declaredLength == 96);
    CHECK(header->trailingBytes() == 32);
    // Optional manual validation of a locally owned, unpublished image.
    // CI never requires any proprietary firmware test fixture.
    if (argc == 2) {
        std::ifstream firmware(argv[1], std::ios::binary);
        CHECK(firmware.good());
        const std::vector<std::uint8_t> image{
            std::istreambuf_iterator<char>(firmware),
            std::istreambuf_iterator<char>()
        };
        CHECK(image.size() == 262144);
        const auto actual = decodeTools13Header(image);
        CHECK(actual.has_value());
        CHECK(actual->imageVersion == 1);
        CHECK(actual->declaredLength == 166256);
        CHECK(actual->trailingBytes() == 95888);
        CHECK(std::all_of(image.begin() + actual->declaredLength,
                          image.end(), [](std::uint8_t b) { return b == 0xff; }));
    }

    xmos[0] = 0;
    CHECK(!decodeTools13Header(xmos).has_value());

    // Exact bytes from the user's locally verified Scarlett XMOS header,
    // not the firmware or executable payload.
    std::array<std::uint8_t, 28> knownHeader = {
        0x7b,0x8a,0xff,0,0xc0,0x82,0x9c,0x4b,
        0xd9,0xe7,0x08,0x68,2,0,0,0,
        0x0e,0x91,0x40,0,0x80,0,0,0,
        0x0e,0x91,0x40,0
    };
    CHECK(getXmosEncodedWord(knownHeader, 0) == kTools13Magic);
    CHECK(getXmosEncodedWord(knownHeader, 20) == 1);
    CHECK(getXmosEncodedWord(knownHeader, 24) == 166256);
    return 0;
}
