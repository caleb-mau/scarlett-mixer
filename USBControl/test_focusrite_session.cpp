#include "FocusriteDcpSession.hpp"

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <stdexcept>
#include <vector>

using namespace mixspan::focusrite;

#define CHECK(condition) do { \
  if (!(condition)) { \
    std::fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #condition); \
    std::abort(); \
  } \
} while (false)

class FakeFocusrite : public IFrameExchange {
public:
    enum class Damage { none, wrongSequence, wrongOpcode, deviceError,
                        wrongLength, reservedBytes };
    Damage damage = Damage::none;
    unsigned requests = 0;

    std::vector<std::uint8_t> exchange(
        std::span<const std::uint8_t> input,
        std::size_t expectedBytes) override {
        CHECK(input.size() >= 16);
        CHECK(get32(input, 0) == 0x4005);
        CHECK(get16(input, 4) == 12);
        const auto segment = get32(input, 16);
        const auto offset = get32(input, 20);
        const auto count = get32(input, 24);
        CHECK(segment == 1);
        CHECK(count == expectedBytes);
        CHECK(offset == requests * 1024);
        ++requests;

        std::vector<std::uint8_t> response(16 + expectedBytes, 0);
        put32(response, 0, get32(input, 0));
        put16(response, 4, static_cast<std::uint16_t>(expectedBytes));
        put16(response, 6, get16(input, 6));
        for (std::size_t i = 0; i < expectedBytes; ++i) {
            response[16 + i] = static_cast<std::uint8_t>((offset + i) & 0xFF);
        }
        switch (damage) {
        case Damage::none: break;
        case Damage::wrongSequence: ++response[6]; break;
        case Damage::wrongOpcode: ++response[0]; break;
        case Damage::deviceError: response[8] = 1; break;
        case Damage::wrongLength: response.pop_back(); break;
        case Damage::reservedBytes: response[12] = 1; break;
        }
        return response;
    }
};

template <typename F>
void expectRuntimeError(F&& callback) {
    bool raised = false;
    try { callback(); }
    catch (const std::runtime_error&) { raised = true; }
    CHECK(raised);
}

int main() {
    FakeFocusrite device;
    ReadOnlyDcpSession session(device);
    ReadOnlyNvmReader reader(session);

    const auto data = reader.downloadSegment(1, 2050);
    CHECK(data.size() == 2050);
    CHECK(device.requests == 3);
    CHECK(session.nextSequence() == 4);
    for (std::size_t i = 0; i < data.size(); ++i) {
        CHECK(data[i] == static_cast<std::uint8_t>(i & 0xFF));
    }

    for (const auto mode : {FakeFocusrite::Damage::wrongSequence,
                            FakeFocusrite::Damage::wrongOpcode,
                            FakeFocusrite::Damage::deviceError,
                            FakeFocusrite::Damage::wrongLength,
                            FakeFocusrite::Damage::reservedBytes}) {
        FakeFocusrite faulty;
        faulty.damage = mode;
        ReadOnlyDcpSession faultySession(faulty);
        ReadOnlyNvmReader faultyReader(faultySession);
        expectRuntimeError([&] { (void)faultyReader.downloadSegment(1, 8); });
    }

    FakeFocusrite rejecting;
    ReadOnlyDcpSession locked(rejecting);
    bool mutatingBlocked = false;
    try { (void)locked.read(Command::flashProgram, {}, 0); }
    catch (const std::invalid_argument&) { mutatingBlocked = true; }
    CHECK(mutatingBlocked);
    CHECK(rejecting.requests == 0);
    return 0;
}
