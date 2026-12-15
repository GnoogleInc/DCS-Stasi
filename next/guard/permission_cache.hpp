#pragma once
#include "guard_policy.hpp"
#include <array>
#include <algorithm>

namespace stasi::guard {
enum class Work : unsigned { normal = 1, optional = 2 };
struct Binding { std::uint64_t guard, session, receiver; bool operator==(const Binding&) const = default; };
struct Challenge { Binding binding; std::uint64_t id; };
struct Permit { Challenge challenge; std::uint64_t sequence, power_revision, safety_revision; unsigned classes; };
// Transport must authenticate the current guard before dispatching to this class.
// IDs are correlation tokens, not credentials. No network/IPC is implemented here.
class PermissionCache {
    struct Pending { std::uint64_t id = 0; Time issued{}; };
    Binding binding_;
    std::array<Pending,3> pending_{};
    std::optional<Time> last_issue_, expires_, last_seen_;
    std::uint64_t next_ = 0, sequence_ = 0, power_ = 0, safety_ = 0;
    unsigned classes_ = 0;
    bool fenced_ = false;
    bool valid_binding() const { return binding_.guard && binding_.session && binding_.receiver; }
    void clear() { classes_ = 0; expires_.reset(); pending_ = {}; }
    bool clock(Time now) {
        if (last_seen_ && now < *last_seen_) fence();
        last_seen_ = now;
        return !fenced_;
    }
public:
    explicit PermissionCache(Binding binding) : binding_(binding) {}
    std::optional<Challenge> issue(Time now) {
        if (!clock(now) || !valid_binding()) return {};
        if (last_issue_ && now < *last_issue_) { fence(); return {}; }
        if (last_issue_ && now - *last_issue_ < 1s) return {};
        for (auto& p : pending_) if (p.id && now - p.issued >= 3s) p = {};
        for (auto& p : pending_) if (!p.id) {
            if (next_ == UINT64_MAX) { fence(); return {}; }
            p = {++next_, now}; last_issue_ = now;
            return Challenge{binding_, p.id};
        }
        return {};
    }
    bool accept(Time now, const Permit& permit, bool authenticated) {
        if (!clock(now) || !authenticated || permit.challenge.binding != binding_ ||
            permit.sequence <= sequence_ || permit.power_revision < power_ ||
            permit.safety_revision < safety_ || (permit.classes & ~3u) ||
            ((permit.classes & 2u) && !(permit.classes & 1u))) return false;
        for (auto& p : pending_) if (p.id && p.id == permit.challenge.id) {
            if (now < p.issued || now - p.issued >= 3s) return false;
            auto id = p.id; expires_ = p.issued + 3s;
            sequence_ = permit.sequence; power_ = permit.power_revision;
            safety_ = permit.safety_revision; classes_ = permit.classes;
            for (auto& q : pending_) if (q.id <= id) q = {};
            return true;
        }
        return false;
    }
    bool restrict(Binding binding, std::uint64_t power, std::uint64_t safety, bool authenticated) {
        if (fenced_ || !authenticated || binding != binding_ || power < power_ || safety < safety_) return false;
        power_ = power; safety_ = safety; clear(); return true;
    }
    bool permits(Time now, Work work) {
        return clock(now) && expires_ && last_issue_ && now >= *last_issue_ && now < *expires_ &&
            (classes_ & static_cast<unsigned>(work)) != 0;
    }
    void fence() { fenced_ = true; clear(); }
};
} // namespace stasi::guard
