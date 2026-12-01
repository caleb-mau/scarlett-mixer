#pragma once
// Bounded SPSC handoff between network receive thread and audio render thread.
// One producer and one consumer ONLY. No heap allocation, locks or OS calls
// in push/pop. Never expose these methods to multiple concurrent writers.
#include "RtpL16.hpp"
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace mixspan::network {

struct PacketBuffer {
  std::array<std::uint8_t,kMaxPacketBytes> bytes{};
  std::size_t size=0;
};

class SpscPacketQueue final {
 public:
  static constexpr std::size_t capacity=128;

  SpscPacketQueue()=default;
  SpscPacketQueue(const SpscPacketQueue&)=delete;
  SpscPacketQueue& operator=(const SpscPacketQueue&)=delete;

  bool tryPush(const std::uint8_t *data,std::size_t bytes) noexcept{
    if(!data||bytes==0||bytes>kMaxPacketBytes)return false;
    const auto head=head_.load(std::memory_order_relaxed);
    const auto next=(head+1)%capacity;
    if(next==tail_.load(std::memory_order_acquire)){
      drops_.fetch_add(1,std::memory_order_relaxed);
      return false;
    }
    auto &slot=packets_[head];
    std::memcpy(slot.bytes.data(),data,bytes);
    slot.size=bytes;
    head_.store(next,std::memory_order_release);
    return true;
  }
  bool tryPop(PacketBuffer &packet)noexcept{
    const auto tail=tail_.load(std::memory_order_relaxed);
    if(tail==head_.load(std::memory_order_acquire))return false;
    const auto &slot=packets_[tail];
    packet.size=slot.size;
    std::memcpy(packet.bytes.data(),slot.bytes.data(),slot.size);
    tail_.store((tail+1)%capacity,std::memory_order_release);
    return true;
  }
  std::uint64_t drops()const noexcept{
    return drops_.load(std::memory_order_acquire);
  }
 private:
  alignas(64) std::array<PacketBuffer,capacity> packets_{};
  alignas(64) std::atomic<std::size_t> head_{0};
  alignas(64) std::atomic<std::size_t> tail_{0};
  std::atomic<std::uint64_t> drops_{0};
};
} // namespace mixspan::network
