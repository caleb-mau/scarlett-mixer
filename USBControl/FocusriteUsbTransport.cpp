#include "FocusriteUsbTransport.hpp"
// libusb is a C header with zero-length / flexible arrays on some versions.
#if defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wpedantic"
#endif
#include <libusb.h>
#if defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic pop
#endif
#include <algorithm>
#include <array>
#include <cstring>
#include <limits>
#include <stdexcept>
#include <string>

namespace mixspan::focusrite {
namespace {
constexpr std::uint8_t kClassOut = 0x21;
constexpr std::uint8_t kClassIn = 0xA1;
constexpr std::uint8_t kSendRequest = 2;
constexpr std::uint8_t kReadReply = 3;
constexpr std::uint8_t kGlobalInfo = 0;
constexpr int kKnownControlInterface = 3;
constexpr std::size_t kMaxRequestPayload = 48;
constexpr std::size_t kMaxResponsePayload = 1024;

std::runtime_error usbError(const char* stage, int code) {
    return std::runtime_error(std::string(stage) + ": " +
                              libusb_error_name(code));
}
void ensureInitialized(libusb_context*& ctx) {
    const int result = libusb_init(&ctx);
    if (result < 0) throw usbError("libusb_init", result);
}
bool isInterruptInput(const libusb_endpoint_descriptor& endpoint) {
    return (endpoint.bEndpointAddress & LIBUSB_ENDPOINT_DIR_MASK) ==
               LIBUSB_ENDPOINT_IN &&
           (endpoint.bmAttributes & LIBUSB_TRANSFER_TYPE_MASK) ==
               LIBUSB_TRANSFER_TYPE_INTERRUPT;
}
} // namespace

FocusriteUsbTransport::FocusriteUsbTransport() = default;
FocusriteUsbTransport::~FocusriteUsbTransport() { close(); }
bool FocusriteUsbTransport::isOpen() const noexcept {
    return device_ != nullptr && claimedInterface_ >= 0;
}
void FocusriteUsbTransport::close() noexcept {
    if (device_ != nullptr) {
        if (claimedInterface_ >= 0) {
            (void)libusb_release_interface(device_, claimedInterface_);
        }
        libusb_close(device_);
    }
    device_ = nullptr;
    claimedInterface_ = -1;
    interruptIn_ = 0;
    if (context_) libusb_exit(context_);
    context_ = nullptr;
}
std::vector<FocusriteUsbTransport::DeviceInfo> FocusriteUsbTransport::listFocusrite() {
    libusb_context* context = nullptr;
    ensureInitialized(context);
    std::vector<DeviceInfo> found;
    libusb_device** devices = nullptr;
    const auto number = libusb_get_device_list(context, &devices);
    if (number < 0) {
        libusb_exit(context);
        throw usbError("libusb_get_device_list", static_cast<int>(number));
    }
    for (std::ptrdiff_t i = 0; i < number; ++i) {
        libusb_device_descriptor descriptor{};
        if (libusb_get_device_descriptor(devices[i], &descriptor) != 0) continue;
        if (descriptor.idVendor != kVendorId) continue;
        found.push_back(DeviceInfo{descriptor.idVendor, descriptor.idProduct,
                                   descriptor.bcdDevice,
                                   libusb_get_bus_number(devices[i]),
                                   libusb_get_device_address(devices[i])});
    }
    libusb_free_device_list(devices, 1);
    libusb_exit(context);
    return found;
}

void FocusriteUsbTransport::openSolo4() {
    if (context_) throw std::logic_error("USB session already initialized");
    try {
        ensureInitialized(context_);
        device_ = libusb_open_device_with_vid_pid(
            context_, kVendorId, kSolo4ProductId);
        if (!device_) throw std::runtime_error(
            "Scarlett Solo 4th Gen (1235:8218) not accessible");

        libusb_device_descriptor descriptor{};
        const int descStatus = libusb_get_device_descriptor(
            libusb_get_device(device_), &descriptor);
        if (descStatus < 0) throw usbError("read device descriptor", descStatus);
        if (descriptor.idVendor != kVendorId ||
            descriptor.idProduct != kSolo4ProductId) {
            throw std::runtime_error("unexpected device identity");
        }

        libusb_config_descriptor* config = nullptr;
        const auto cfgStatus = libusb_get_active_config_descriptor(
            libusb_get_device(device_), &config);
        if (cfgStatus < 0) throw usbError("read active configuration", cfgStatus);
        for (std::uint8_t i = 0; i < config->bNumInterfaces; ++i) {
            const auto& iface = config->interface[i];
            for (int alt = 0; alt < iface.num_altsetting; ++alt) {
                const auto& setting = iface.altsetting[alt];
                if (setting.bInterfaceNumber != kKnownControlInterface ||
                    setting.bAlternateSetting != 0) continue;
                for (std::uint8_t j = 0; j < setting.bNumEndpoints; ++j) {
                    const auto& endpoint = setting.endpoint[j];
                    if (isInterruptInput(endpoint)) {
                        interruptIn_ = endpoint.bEndpointAddress;
                        break;
                    }
                }
            }
        }
        libusb_free_config_descriptor(config);
        if (!interruptIn_) throw std::runtime_error(
            "known Scarlett vendor interface with interrupt IN was not found");

        // Do NOT call libusb_detach_kernel_driver or enable auto detach.
        // If the OS or Focusrite Control owns the interface, report BUSY.
        const int claimStatus = libusb_claim_interface(
            device_, kKnownControlInterface);
        if (claimStatus < 0) throw usbError(
            "claim Scarlett control interface (never force detach)", claimStatus);
        claimedInterface_ = kKnownControlInterface;
    } catch (...) {
        close();
        throw;
    }
}

std::vector<std::uint8_t> FocusriteUsbTransport::readGlobalInfo() {
    if (!isOpen()) throw std::logic_error("Scarlett USB control not open");
    std::vector<std::uint8_t> result(24);
    const int count = libusb_control_transfer(
        device_, kClassIn, kGlobalInfo, 0,
        static_cast<std::uint16_t>(claimedInterface_),
        result.data(), static_cast<std::uint16_t>(result.size()), 50);
    if (count < 0) throw usbError("read global info", count);
    if (count != static_cast<int>(result.size())) {
        throw std::runtime_error("incomplete global-info response");
    }
    return result;
}

std::vector<std::uint8_t> FocusriteUsbTransport::exchange(
    std::span<const std::uint8_t> framedRequest, std::size_t expectedPayloadBytes) {
    if (!isOpen()) throw std::logic_error("Scarlett USB control not open");
    if (framedRequest.size() < kHeaderBytes ||
        framedRequest.size() > kHeaderBytes + kMaxRequestPayload ||
        expectedPayloadBytes > kMaxResponsePayload) {
        throw std::invalid_argument("USB DCP frame outside safe length bounds");
    }
    const Command command = static_cast<Command>(get32(framedRequest, 0));
    if (!isPermittedReadCommand(command)) {
        throw std::invalid_argument("USB DCP command not on read-only allowlist");
    }
    if (get16(framedRequest, 4) != framedRequest.size() - kHeaderBytes ||
        get32(framedRequest, 8) != 0 || framedRequest[12] != 0 ||
        framedRequest[13] != 0 || framedRequest[14] != 0 ||
        framedRequest[15] != 0) {
        throw std::invalid_argument("malformed DCP request header");
    }
    // libusb's OUT transfer sends a *read-only* vendor command. Although the
    // USB transfer direction is OUT, the command's semantics are read-only.
    std::vector<std::uint8_t> outgoing(framedRequest.begin(), framedRequest.end());
    const int sent = libusb_control_transfer(
        device_, kClassOut, kSendRequest, 0,
        static_cast<std::uint16_t>(claimedInterface_),
        outgoing.data(), static_cast<std::uint16_t>(outgoing.size()),
        kTimeoutMs);
    if (sent < 0) throw usbError("read-only DCP command request", sent);
    if (sent != static_cast<int>(outgoing.size())) {
        throw std::runtime_error("short DCP command write");
    }

    bool acknowledged = false;
    for (int attempt = 0; attempt < 8; ++attempt) {
        std::array<std::uint8_t, 64> notification{};
        int actual = 0;
        const int status = libusb_interrupt_transfer(
            device_, interruptIn_, notification.data(),
            static_cast<int>(notification.size()), &actual, kTimeoutMs);
        if (status < 0) throw usbError("wait for Scarlett ACK", status);
        if (actual >= 8 && (get32(notification, 0) & 1u) != 0u) {
            acknowledged = true;
            break;
        }
    }
    if (!acknowledged) throw std::runtime_error(
        "Scarlett did not acknowledge DCP request");

    std::vector<std::uint8_t> response(
        kHeaderBytes + expectedPayloadBytes, 0);
    const int read = libusb_control_transfer(
        device_, kClassIn, kReadReply, 0,
        static_cast<std::uint16_t>(claimedInterface_), response.data(),
        static_cast<std::uint16_t>(response.size()), kTimeoutMs);
    if (read < 0) throw usbError("read DCP response", read);
    if (read != static_cast<int>(response.size())) {
        throw std::runtime_error("short DCP response");
    }
    return response;
}
} // namespace mixspan::focusrite
