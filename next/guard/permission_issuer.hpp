#pragma once
#include "permission_cache.hpp"

namespace stasi::guard {
struct Restriction { Binding binding; std::uint64_t power_revision, safety_revision; };
// Trusted guard-side policy boundary. The external transport must authenticate
// both endpoints; a caller cannot use a binding or challenge ID as a credential.
// Single receiver, one guard instance, no reconnect or clock reset.
class PermissionIssuer {
    Binding binding_;
    std::optional<Time> last_, updated_;
    Power power_=Power::unknown;
    unsigned classes_=0;
    std::uint64_t power_revision_=1, safety_revision_=1, sequence_=0, challenge_=0;
    bool fenced_=false;
    bool clock(Time now) {
        if (last_ && now < *last_) fence();
        last_=now;
        return !fenced_;
    }
    bool bump(std::uint64_t& n) {
        if (n==UINT64_MAX) { fence(); return false; }
        ++n; return true;
    }
public:
    explicit PermissionIssuer(Binding b):binding_(b) {
        if (!b.guard || !b.session || !b.receiver) fence();
    }
    void fence() { fenced_=true; classes_=0; updated_.reset(); }
    // Invoke only from the monitor owner with the current work mask and power
    // observation. A changed mask or power state advances the matching revision.
    // The caller must send restriction notices before publishing more work.
    bool update(Time now, Power power, unsigned classes, bool terminal=false) {
        if (!clock(now) || terminal || (classes & ~3u) || classes==2u) { fence(); return false; }
        if (power!=Power::ac) classes=0;
        if (power!=power_ && !bump(power_revision_)) return false;
        if (classes!=classes_ && !bump(safety_revision_)) return false;
        power_=power; classes_=classes; updated_=now;
        return true;
    }
    Restriction restriction() const { return {binding_,power_revision_,safety_revision_}; }
    // current_classes must be evaluated from the monitor at this invocation,
    // not cached from the last poll. Stale grants are not generated.
    std::optional<Permit> reply(Time now, const Challenge& q, bool authenticated, unsigned current_classes) {
        if (!clock(now) || !authenticated || q.binding!=binding_ || !q.id || q.id<=challenge_ ||
                !updated_ || now-*updated_>=1s || (current_classes & ~3u) || current_classes==2u)
            return {};
        challenge_=q.id;
        if (!bump(sequence_)) return {};
        return Permit{q,sequence_,power_revision_,safety_revision_,classes_ & current_classes};
    }
};
} // namespace stasi::guard
