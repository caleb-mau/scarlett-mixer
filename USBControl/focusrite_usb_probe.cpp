#include "FocusriteUsbTransport.hpp"
#include <algorithm>
#include <charconv>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <stdexcept>
#include <string_view>

using namespace mixspan::focusrite;
namespace {
std::uint32_t decimal(const char* arg) {
    std::uint32_t result = 0;
    const std::string_view value(arg);
    const auto parsed = std::from_chars(value.data(), value.data() + value.size(), result);
    if (parsed.ec != std::errc{} || parsed.ptr != value.data() + value.size())
        throw std::invalid_argument("expected unsigned decimal argument");
    return result;
}
void help() {
    std::puts("MixSpan Focusrite read-only USB research (Solo 4th Gen 1235:8218 only)");
    std::puts("  --list                         enumerate Focusrite USB devices (no claims)");
    std::puts("  --global-info                  24-byte information query (opt-in)");
    std::puts("  --read-nvm SEGMENT BYTES FILE  read up to 262144 bytes to local file (opt-in)");
    std::puts("No writes, resets, flashes or kernel-driver detaching are supported.");
}
} // namespace
int main(int argc, char** argv) {
    try {
        if (argc == 2 && std::string_view(argv[1]) == "--list") {
            const auto devices = FocusriteUsbTransport::listFocusrite();
            for (const auto& device : devices) {
                std::printf("Focusrite USB %04x:%04x bcd=%04x bus=%u address=%u%s\n",
                    device.vendor, device.product, device.deviceVersion,
                    device.bus, device.address,
                    device.product == FocusriteUsbTransport::kSolo4ProductId ?
                        " (supported probe target)" : " (enumeration only)");
            }
            if (devices.empty()) std::puts("No Focusrite USB devices detected.");
            return 0;
        }
        if (argc == 2 && std::string_view(argv[1]) == "--global-info") {
            FocusriteUsbTransport transport;
            transport.openSolo4();
            const auto info = transport.readGlobalInfo();
            std::puts("Scarlett read-only global info (24 bytes):");
            for (std::uint8_t byte : info) std::printf("%02x ", byte);
            std::putchar('\n');
            return 0;
        }
        if (argc == 5 && std::string_view(argv[1]) == "--read-nvm") {
            const auto segment = decimal(argv[2]);
            const auto bytes = decimal(argv[3]);
            if (segment > 16 || bytes == 0 || bytes > 262144)
                throw std::invalid_argument("segment (0..16) or length (1..262144) outside guardrails");
            FocusriteUsbTransport transport;
            transport.openSolo4();
            // Verify global info before attempting a DCP read.
            (void)transport.readGlobalInfo();
            ReadOnlyDcpSession session(transport);
            ReadOnlyNvmReader reader(session);
            const auto downloaded = reader.downloadSegment(segment, bytes);
            std::ofstream out(argv[4], std::ios::binary | std::ios::trunc);
            if (!out) throw std::runtime_error("unable to open local output file");
            out.write(reinterpret_cast<const char*>(downloaded.data()),
                      static_cast<std::streamsize>(downloaded.size()));
            if (!out) throw std::runtime_error("local firmware output write failed");
            std::printf("Read %zu bytes into local file\n", downloaded.size());
            return 0;
        }
        help();
        return argc == 1 || (argc == 2 && std::string_view(argv[1]) == "--help") ? 0 : 2;
    } catch (const std::exception& error) {
        std::fprintf(stderr, "Focusrite read-only probe: %s\n", error.what());
        return 1;
    }
}
