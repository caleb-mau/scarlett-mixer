#ifdef NDEBUG
#undef NDEBUG
#endif
#include "SpscPacketQueue.hpp"
#include <array>
#include <atomic>
#include <cassert>
#include <cstddef>
#include <cstdint>
#include <iostream>
#include <thread>
using namespace mixspan::network;

int main(){
  SpscPacketQueue queue;
  PacketBuffer empty;
  assert(!queue.tryPop(empty));
  assert(!queue.tryPush(nullptr,10));
  assert(!queue.tryPush(empty.bytes.data(),0));
  assert(!queue.tryPush(empty.bytes.data(),kMaxPacketBytes+1));

  constexpr std::size_t packets=10000;
  std::atomic<bool> start{false};
  std::atomic<bool> failed{false};
  std::thread writer([&]{
    while(!start.load(std::memory_order_acquire))std::this_thread::yield();
    for(std::uint32_t i=0;i<packets;++i){
      std::array<std::uint8_t,12> bytes{};
      write32(bytes.data(),i);
      write32(bytes.data()+4,~i);
      bytes[8]=static_cast<std::uint8_t>(i);
      while(!queue.tryPush(bytes.data(),bytes.size())){
        std::this_thread::yield();
      }
    }
  });
  std::thread reader([&]{
    PacketBuffer slot;
    start.store(true,std::memory_order_release);
    for(std::uint32_t i=0;i<packets;++i){
      while(!queue.tryPop(slot))std::this_thread::yield();
      if(slot.size!=12||read32(slot.bytes.data())!=i||
         read32(slot.bytes.data()+4)!=~i||
         slot.bytes[8]!=static_cast<std::uint8_t>(i)){
        failed.store(true,std::memory_order_relaxed);
      }
    }
  });
  writer.join();
  reader.join();
  assert(!failed.load(std::memory_order_relaxed));
  assert(!queue.tryPop(empty));

  // Fill exactly capacity-1 slots; next push fails but never overwrites
  // packets still held by the consumer.
  std::array<std::uint8_t,8> sample{};
  for(std::size_t i=0;i<SpscPacketQueue::capacity-1;++i)
    assert(queue.tryPush(sample.data(),sample.size()));
  assert(!queue.tryPush(sample.data(),sample.size()));
  assert(queue.drops()>=1);
  for(std::size_t i=0;i<SpscPacketQueue::capacity-1;++i)
    assert(queue.tryPop(empty)&&empty.size==8);
  assert(!queue.tryPop(empty));
  std::cout<<"MIXSPAN_RTP_SPSC_TESTS_OK 10000 ordered packets and full queue\n";
}
