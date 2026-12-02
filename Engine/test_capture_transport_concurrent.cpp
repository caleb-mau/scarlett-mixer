#include "CaptureTransport.hpp"
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <thread>

using namespace scarlett::audio;
static void check(bool ok) { if (!ok) std::abort(); }
constexpr std::size_t batches = 20000;
constexpr std::size_t block = 11;
int main() {
    CaptureTransport<17> transport;
    std::atomic<bool> done{false};
    std::size_t accepted[2]{}, received[2]{};
    auto reader = [&](auto& queue, int sign, std::size_t& total) {
        float l[7], r[7];
        float last = 0;
        auto drain = [&] {
            const auto n = queue.consume(l, r, 7);
            for (std::size_t i = 0; i < n; ++i) {
                check(l[i] * sign > last && r[i] == -l[i]);
                last = l[i] * sign;
            }
            for (auto i = n; i < 7; ++i) check(l[i] == 0 && r[i] == 0);
            total += n;
            return n;
        };
        while (!done.load(std::memory_order_acquire)) {
            if (!drain()) std::this_thread::yield();
        }
        while (drain()) {}
    };
    // Force initial overflow independently of scheduler timing.
    float l[block], r[block];
    auto publish = [&](std::size_t batch) {
        for (std::size_t i = 0; i < block; ++i) {
            l[i] = static_cast<float>(batch * block + i + 1);
            r[i] = -l[i];
        }
        accepted[0] += transport.broadcast.publish(l, r, block);
        accepted[1] += transport.chatMic.publish(r, l, block);
    };
    publish(0);
    publish(1);
    std::thread a([&] { reader(transport.broadcast, 1, received[0]); });
    std::thread b([&] { reader(transport.chatMic, -1, received[1]); });
    for (std::size_t i = 2; i < batches; ++i) {
        publish(i);
        if (i % 8 == 0) std::this_thread::yield();
    }
    done.store(true, std::memory_order_release);
    a.join();
    b.join();
    check(received[0] == accepted[0] && received[1] == accepted[1]);
    check(accepted[0] + transport.broadcast.dropped() == batches * block);
    check(accepted[1] + transport.chatMic.dropped() == batches * block);
    check(transport.broadcast.dropped() >= 6 && transport.chatMic.dropped() >= 6);
    std::printf("Broadcast received %zu; Chat Mic received %zu; attempted %zu each\n",
                received[0], received[1], batches * block);
}
