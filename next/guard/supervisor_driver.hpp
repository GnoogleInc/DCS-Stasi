#pragma once
#include "supervisor_core.hpp"
#include <array>

namespace stasi::guard {
// A trusted adapter must recheck retained process ownership at invocation.
// Submission is not a checkpoint receipt or evidence of process exit.
enum class Submission { not_attempted, submitted, denied, uncertain };
struct DriverResult {
    SupervisorResult supervisor;
    Submission submission;
};
class SupervisorDriver {
    SupervisorCore core_;
    std::array<Submission,4> attempts_{};
public:
    explicit SupervisorDriver(CpuProfile profile, bool termination_opt_in = false)
        : core_(std::move(profile), termination_opt_in) {}
    SensorGate& sensor() { return core_.sensor(); }
    bool heartbeat(Time now, std::uint64_t sequence, bool authenticated) {
        return core_.heartbeat(now,sequence,authenticated);
    }
    bool begin_live(Time now) { return core_.begin_live(now); }
    unsigned allowed_classes(Time now) const { return core_.allowed_classes(now); }
    Submission attempted(StopAction action) const { return attempts_.at(static_cast<unsigned>(action)); }
    // Called by an independent monotonic poller. Both callbacks must be bounded,
    // nonblocking, and must never call back into this driver. A future OS adapter
    // must verify ownership again inside submit; no live adapter is supplied here.
    template<class Verify, class Submit>
    DriverResult step(Time now, Sample host, StopEvidence evidence, bool owner_stop,
                      Verify&& verify, Submit&& submit) {
        auto r=core_.tick(now,host,evidence,owner_stop);
        auto action=r.stop.action;
        if (action==StopAction::none) return {r,Submission::not_attempted};
        auto& receipt=attempts_.at(static_cast<unsigned>(action));
        if (receipt!=Submission::not_attempted) return {r,receipt};
        // Mark uncertainty before invoking external code. Never retry a failed,
        // denied or throwing invocation. The coordinator still owns deadlines.
        receipt=Submission::uncertain;
        try {
            if (!evidence.owned_process || evidence.exited || !verify()) receipt=Submission::denied;
            else receipt=submit(action) ? Submission::submitted : Submission::uncertain;
        } catch (...) { receipt=Submission::uncertain; }
        return {r,receipt};
    }
};
} // namespace stasi::guard
