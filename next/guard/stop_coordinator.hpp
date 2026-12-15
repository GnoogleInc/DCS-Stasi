#pragma once
#include "guard_policy.hpp"
#include <algorithm>

namespace stasi::guard {
enum class StopPhase { idle, checkpoint_wait, closing, terminating, manual_stop, exited };
enum class StopAction { none, checkpoint, close, terminate };
enum class StopCause { unplug, unknown_power, resource_pressure, guard_lost, owner_stop, critical };
enum class SaveOutcome { last_verified, new_verified, unknown };
struct StopEvidence {
    bool owned_process = false; // proven by retained process handle, never PID alone
    bool exited = false;        // confirmed on that same handle
    bool checkpoint_safe = false;
    bool checkpoint_supported = false;
    bool checkpoint_verified = false; // verified receipt for this stop only
    bool close_supported = false;
};
struct StopDecision {
    StopPhase phase;
    StopAction action;
    SaveOutcome save;
    bool work_revoked;
};
class StopCoordinator {
    StopPhase phase_ = StopPhase::idle;
    SaveOutcome save_ = SaveOutcome::last_verified;
    std::optional<Time> first_, deadline_, last_;
    bool urgent_ = false;
    bool allow_termination_;
    std::uint32_t causes_ = 0;
    StopDecision decision(StopAction action = StopAction::none) const {
        return {phase_, action, save_, phase_ != StopPhase::idle};
    }
    StopDecision close(Time now, const StopEvidence& e) {
        if (!e.owned_process) { phase_ = StopPhase::manual_stop; return decision(); }
        phase_ = StopPhase::closing;
        deadline_ = now + (urgent_ ? 5s : 15s);
        if (!e.close_supported) {
            // No verified graceful close route. Never invent an acknowledgement.
            if (!allow_termination_) { phase_ = StopPhase::manual_stop; return decision(); }
        }
        return decision(e.close_supported ? StopAction::close : StopAction::none);
    }
public:
    explicit StopCoordinator(bool termination_opt_in = false) : allow_termination_(termination_opt_in) {}
    StopDecision trigger(Time now, StopCause cause, const StopEvidence& e) {
        causes_ |= 1u << static_cast<unsigned>(cause);
        const bool first = !first_;
        if (first) first_ = now;
        if (cause == StopCause::critical) urgent_ = true;
        if (first) {
            last_ = now;
            if (e.owned_process && e.exited) { phase_ = StopPhase::exited; return decision(); }
            if (!urgent_ && e.owned_process && e.checkpoint_safe && e.checkpoint_supported) {
                phase_ = StopPhase::checkpoint_wait;
                deadline_ = now + 10s;
                save_ = SaveOutcome::unknown;
                return decision(StopAction::checkpoint);
            }
            return close(now, e);
        }
        return tick(now, e);
    }
    StopDecision tick(Time now, const StopEvidence& e) {
        if (phase_ == StopPhase::idle || phase_ == StopPhase::exited) return decision();
        const bool clock_fault = last_ && now < *last_;
        last_ = now;
        if (e.owned_process && e.exited) { phase_ = StopPhase::exited; return decision(); }
        if (!e.owned_process) { phase_ = StopPhase::manual_stop; return decision(); }
        if (phase_ == StopPhase::manual_stop) return decision();
        if (phase_ == StopPhase::checkpoint_wait) {
            if (e.checkpoint_verified && !clock_fault && now <= *deadline_) save_ = SaveOutcome::new_verified;
            if (urgent_ || clock_fault || !e.checkpoint_safe || now >= *deadline_ || save_ == SaveOutcome::new_verified)
                return close(now, e);
        } else if (phase_ == StopPhase::closing) {
            if (urgent_) deadline_ = std::min(*deadline_, now + 5s);
            if (clock_fault || now >= *deadline_) {
                if (!allow_termination_) { phase_ = StopPhase::manual_stop; return decision(); }
                phase_ = StopPhase::terminating;
                deadline_ = now + 5s;
                return decision(StopAction::terminate);
            }
        } else if (phase_ == StopPhase::terminating && (clock_fault || now >= *deadline_)) {
            phase_ = StopPhase::manual_stop;
        }
        return decision();
    }
    std::uint32_t causes() const { return causes_; }
    std::optional<Time> first_trigger() const { return first_; }
    std::optional<Time> deadline() const { return deadline_; }
};

// The supervisor must call this from an independent clock-driven loop.
// A new instance/epoch requires a new watchdog, not a heartbeat reset.
class Watchdog {
    std::optional<Time> last_;
    std::uint64_t sequence_ = 0;
    mutable bool fenced_ = false;
public:
    bool observe(Time now, std::uint64_t sequence) {
        if (fenced_ || (last_ && expired(now)) || !sequence || sequence <= sequence_) return false;
        last_ = now; sequence_ = sequence; return true;
    }
    bool expired(Time now) const {
        if (last_ && (now < *last_ || now - *last_ >= 3s)) fenced_ = true;
        return fenced_ || !last_;
    }
};
} // namespace stasi::guard
