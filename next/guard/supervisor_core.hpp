#pragma once
#include "sensor_gate.hpp"
#include "stop_coordinator.hpp"

namespace stasi::guard {
struct SupervisorResult { Result policy; StopDecision stop; };
// Clock-driven core, with no OS calls, blocking callbacks or simulator actions.
// Only its future trusted host adapter may dispatch returned stop actions.
class SupervisorCore {
    SensorGate sensor_;
    Policy policy_;
    StopCoordinator stop_;
    Watchdog peer_;
    std::optional<Time> last_tick_;
    bool live_ = false;
    bool owned_and_running_ = false;
    bool startup_cancelled_ = false;
    Result last_{State::startup_hold, Reason::preflight, false, false, false};
    StopDecision decision_{StopPhase::idle, StopAction::none, SaveOutcome::last_verified, false};
public:
    explicit SupervisorCore(CpuProfile profile, bool termination_opt_in = false)
        : sensor_(std::move(profile)), policy_(sensor_.limit()), stop_(termination_opt_in) {}
    SensorGate& sensor() { return sensor_; }
    bool heartbeat(Time now, std::uint64_t sequence, bool authenticated) {
        return authenticated && peer_.observe(now, sequence);
    }
    bool begin_live(Time now) {
        if (live_ || startup_cancelled_ || !owned_and_running_ || !last_.normal_work || decision_.work_revoked || !last_tick_ || now < *last_tick_ ||
            now - *last_tick_ > 1s || peer_.expired(now) || !sensor_.configured() ||
            !policy_.begin_live(now)) return false;
        live_ = true; return true;
    }
    SupervisorResult tick(Time now, Sample host, StopEvidence evidence, bool owner_stop = false) {
        last_tick_ = now;
        owned_and_running_ = evidence.owned_process && !evidence.exited;
        if (!live_ && owner_stop) startup_cancelled_ = true;
        // A temperature embedded in an ordinary host sample is never trusted.
        host.cpu_c = sensor_.consume(now);
        last_ = policy_.update(now, host);
        const bool urgent = (host.cpu_c && *host.cpu_c >= sensor_.limit() - 5) ||
            (host.ram && *host.ram < GiB) || (host.commit && *host.commit < GiB) ||
            (host.disk && *host.disk < 2 * GiB) || host.battery_critical || (host.charge && *host.charge <= 10);
        evidence.checkpoint_safe = evidence.checkpoint_safe && !urgent &&
            host.cpu_c && *host.cpu_c < sensor_.limit() - 10 && host.ram && *host.ram >= 2 * GiB && host.commit &&
            *host.commit >= 2 * GiB && host.disk && *host.disk >= 5 * GiB &&
            (host.power == Power::ac || (host.power == Power::battery && host.charge && *host.charge > 30));
        if (live_ && urgent) decision_ = stop_.trigger(now, StopCause::critical, evidence);
        else if (live_ && (!evidence.owned_process || peer_.expired(now))) decision_ = stop_.trigger(now, StopCause::guard_lost, evidence);
        else if (live_ && host.power == Power::battery) decision_ = stop_.trigger(now, StopCause::unplug, evidence);
        else if (live_ && owner_stop) decision_ = stop_.trigger(now, StopCause::owner_stop, evidence);
        else if (live_ && last_.request_stop) decision_ = stop_.trigger(now,
            last_.reason == Reason::power ? StopCause::unknown_power : StopCause::resource_pressure, evidence);
        else if (live_ && evidence.owned_process && evidence.exited) decision_ = stop_.trigger(now, StopCause::owner_stop, evidence);
        else decision_ = stop_.tick(now, evidence);
        if (urgent || startup_cancelled_ || decision_.work_revoked || peer_.expired(now)) {
            last_.normal_work = false; last_.optional_work = false;
        }
        return {last_, decision_};
    }
    unsigned allowed_classes(Time now) const {
        if (!live_ || !last_tick_ || now < *last_tick_ || now - *last_tick_ >= 2s ||
            peer_.expired(now) || decision_.work_revoked) return 0;
        return (last_.normal_work ? 1u : 0u) | (last_.optional_work ? 2u : 0u);
    }
};
} // namespace stasi::guard
