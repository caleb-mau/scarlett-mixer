#include "OadcFrame.hpp"
#include <array>
#include <cstdio>
#include <cstdlib>
#include <stdexcept>
#include <vector>
using namespace oadc;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "FAIL %d: %s\n", __LINE__, #x); std::abort(); } } while(false)
int main() {
    static_assert(isKnownOperation(Operation::hello));
    static_assert(!isKnownOperation(static_cast<Operation>(0)));
    const Frame example{Operation::controlRead, 42, {'{', '}', '\n'}};
    const auto bytes = encode(example);
    CHECK(bytes.size() == 19);
    CHECK(bytes[0] == 'O' && bytes[1] == 'A' && bytes[2] == 'D' && bytes[3] == 'C');
    CHECK(bytes[4] == 1 && bytes[5] == 0 && bytes[6] == 3 && bytes[7] == 0);
    CHECK(read32(bytes, 8) == 42 && read32(bytes, 12) == 3);
    const auto result = decode(bytes);
    CHECK(result.has_value());
    CHECK(result->operation == Operation::controlRead);
    CHECK(result->sequence == 42);
    CHECK(result->jsonPayload == example.jsonPayload);
    CHECK(!decode(std::span<const std::uint8_t>(bytes).first(5)));
    auto corrupt = bytes;
    corrupt[0] = 'X';
    CHECK(!decode(corrupt));
    corrupt = bytes;
    corrupt[4] = 2;
    CHECK(!decode(corrupt));
    corrupt = bytes;
    corrupt[5] = 1;
    CHECK(!decode(corrupt));
    corrupt = bytes;
    corrupt[6] = 255;
    CHECK(!decode(corrupt));
    corrupt = bytes;
    corrupt[7] = 1;
    CHECK(!decode(corrupt));
    corrupt = bytes;
    write32(corrupt, 8, 0);
    CHECK(!decode(corrupt));
    corrupt = bytes;
    write32(corrupt, 12, 5);
    CHECK(!decode(corrupt));
    corrupt = bytes;
    write32(corrupt, 12, 0xffffffff);
    CHECK(!decode(corrupt));
    corrupt = bytes;
    corrupt.push_back(0);
    CHECK(!decode(corrupt));
    bool badOpcode = false;
    try { (void)encode(Frame{static_cast<Operation>(255), 1, {}}); }
    catch (const std::invalid_argument&) { badOpcode = true; }
    CHECK(badOpcode);
    bool invalidSequence = false;
    try { (void)encode(Frame{Operation::hello, 0, {}}); }
    catch (const std::invalid_argument&) { invalidSequence = true; }
    CHECK(invalidSequence);
    bool invalidLength = false;
    try { (void)encode(Frame{Operation::hello, 1,
        std::vector<std::uint8_t>(maxPayloadBytes + 1)}); }
    catch (const std::length_error&) { invalidLength = true; }
    CHECK(invalidLength);
    const Frame event{Operation::event, 0, {'{', '}'}};
    CHECK(decode(encode(event)).has_value());
    return 0;
}
