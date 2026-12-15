#pragma once
#include "supervisor_driver.hpp"

namespace stasi::guard {
// Trusted acquisition metadata, not a transport credential. Start time is
// used for age, so a slow read cannot become fresh when it finally returns.
struct HostObservation {
    std::uint64_t sequence;
    Time started, completed;
    Sample sample;
};
struct MonitorResult {
    DriverResult result;
    bool host_fresh;
};
// Single-thread-owned scheduling boundary. A production caller must poll
// independently of acquisition and process callbacks, which must be bounded.
class MonitorLoop {
    SupervisorDriver driver_;
    std::optional<Time> last_call_, last_tick_, last_acquired_;
    std::uint64_t observed_ = 0;
    bool fenced_ = false;
    bool fresh_ = false;
    bool current_sample(Time now) const {
        return fresh_ && last_acquired_ && now >= *last_acquired_ && now - *last_acquired_ < 2s;
    }
public:
    explicit MonitorLoop(CpuProfile profile, bool termination_opt_in = false)
        : driver_(std::move(profile), termination_opt_in) {}
    SensorGate& sensor() { return driver_.sensor(); }
    bool heartbeat(Time now, std::uint64_t sequence, bool authenticated) {
        return !fenced_ && driver_.heartbeat(now,sequence,authenticated);
    }
    bool begin_live(Time now) {
        return !fenced_ && current_sample(now) && last_call_ && now >= *last_call_ && driver_.begin_live(now);
    }
    unsigned allowed_classes(Time now) const {
        return !fenced_ && current_sample(now) && last_call_ && now >= *last_call_ ? driver_.allowed_classes(now) : 0;
    }
    template<class Verify, class Submit>
    std::optional<MonitorResult> poll(Time now, const std::optional<HostObservation>& observation,
            StopEvidence evidence, bool owner_stop, Verify&& verify, Submit&& submit) {
        const bool rollback = last_call_ && now < *last_call_;
        if (rollback || owner_stop) fenced_ = true;
        last_call_ = now;
        if (!rollback && !owner_stop && last_tick_ && now >= *last_tick_ && now - *last_tick_ < 1s)
            return {};
        // A late poll is one tick, never a burst of fabricated samples.
        last_tick_ = now;
        Sample host;
        fresh_ = false;
        if (observation && observation->sequence > observed_) {
            // Consume the identity even if invalid, so it cannot be replayed.
            observed_ = observation->sequence;
            if (observation->started <= observation->completed && observation->completed <= now &&
                now - observation->started < 2s &&
                (!last_acquired_ || observation->started > *last_acquired_)) {
                last_acquired_ = observation->started;
                host = observation->sample;
                fresh_ = true;
            }
        }
        if (!fresh_ || rollback) evidence.checkpoint_safe = false;
        auto result=driver_.step(now,host,evidence,owner_stop || rollback,
                                 std::forward<Verify>(verify),std::forward<Submit>(submit));
        return MonitorResult{result,fresh_};
    }
};
} // namespace stasi::guard
