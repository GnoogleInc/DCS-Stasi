#pragma once
#include "monitor_loop.hpp"
#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

namespace stasi::guard {
// Read-only, single-flight diagnostic acquisition. The reader is owned by
// value, and must not capture borrowed state or perform native mutations.
// No hardware call runs under the mailbox mutex. A stuck read is never
// replaced by a second concurrent read. This is not a killable OS worker.
class HostAcquisition {
    struct Shared {
        std::mutex mutex;
        std::condition_variable wake;
        bool stopping=false, busy=false;
        std::uint64_t sequence=0;
        std::optional<Time> requested;
        std::optional<HostObservation> ready;
    };
    std::shared_ptr<Shared> state_=std::make_shared<Shared>();
    std::thread worker_;
public:
    explicit HostAcquisition(std::function<Sample()> reader) {
        worker_=std::thread([s=state_,read=std::move(reader)] {
            for (;;) {
                Time started;
                std::uint64_t sequence;
                {
                    std::unique_lock lock(s->mutex);
                    s->wake.wait(lock,[&]{return s->stopping || s->requested.has_value();});
                    if (s->stopping) return;
                    started=*s->requested;
                    sequence=s->sequence;
                    s->requested.reset();
                }
                Sample sample;
                try { sample=read(); } catch (...) { sample=Sample{}; }
                const auto completed=Clock::now();
                {
                    std::lock_guard lock(s->mutex);
                    if (s->stopping) return;
                    s->ready=HostObservation{sequence,started,completed,sample};
                    s->busy=false;
                }
            }
        });
    }
    HostAcquisition(const HostAcquisition&)=delete;
    HostAcquisition& operator=(const HostAcquisition&)=delete;
    ~HostAcquisition() {
        {
            std::lock_guard lock(state_->mutex);
            state_->stopping=true;
            state_->ready.reset();
        }
        state_->wake.notify_one();
        // A driver call might never return. Do not join it and stall shutdown.
        // The detached diagnostic reader owns its callable and shared state.
        // A production provider should instead be a separately owned process.
        if (worker_.joinable()) worker_.detach();
    }
    bool request() {
        std::unique_lock lock(state_->mutex,std::try_to_lock);
        if (!lock || state_->stopping || state_->busy || state_->ready || state_->sequence==UINT64_MAX) return false;
        ++state_->sequence;
        state_->requested=Clock::now();
        state_->busy=true;
        state_->wake.notify_one();
        return true;
    }
    std::optional<HostObservation> take() {
        std::unique_lock lock(state_->mutex,std::try_to_lock);
        if (!lock || state_->stopping) return {};
        return std::exchange(state_->ready,std::nullopt);
    }
};
} // namespace stasi::guard
