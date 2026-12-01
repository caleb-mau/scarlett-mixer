#pragma once
// Focusrite Control 2 host-behavior research, independent implementation.
// This interface never exposes device-configuration, erase, flash or reset calls.
#include "FocusriteDcpSession.hpp"
#include <cstdint>
#include <memory>
#include <span>
#include <vector>

struct libusb_context;
struct libusb_device_handle;

namespace mixspan::focusrite {

class FocusriteUsbTransport final : public IFrameExchange {
public:
    static constexpr std::uint16_t kVendorId = 0x1235;
    static constexpr std::uint16_t kSolo4ProductId = 0x8218;
    static constexpr unsigned kTimeoutMs = 800;

    FocusriteUsbTransport();
    ~FocusriteUsbTransport() override;
    FocusriteUsbTransport(const FocusriteUsbTransport&) = delete;
    FocusriteUsbTransport& operator=(const FocusriteUsbTransport&) = delete;

    // Opt-in, device-specific: never detach a kernel audio driver, select
    // another vendor's USB device, or forcibly take over a busy interface.
    void openSolo4();
    void close() noexcept;
    [[nodiscard]] bool isOpen() const noexcept;
    [[nodiscard]] std::vector<std::uint8_t> readGlobalInfo();

    std::vector<std::uint8_t> exchange(
        std::span<const std::uint8_t> framedRequest,
        std::size_t expectedPayloadBytes) override;

    struct DeviceInfo {
        std::uint16_t vendor = 0;
        std::uint16_t product = 0;
        std::uint16_t deviceVersion = 0;
        std::uint8_t bus = 0;
        std::uint8_t address = 0;
    };
    [[nodiscard]] static std::vector<DeviceInfo> listFocusrite();

private:
    libusb_context* context_ = nullptr;
    libusb_device_handle* device_ = nullptr;
    int claimedInterface_ = -1;
    std::uint8_t interruptIn_ = 0;
};

} // namespace mixspan::focusrite
