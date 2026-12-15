#pragma once
#include <chrono>
#include <cmath>
#include <cstdint>
#include <optional>
#include <string_view>

namespace stasi::guard {
using Clock = std::chrono::steady_clock;
using Time = Clock::time_point;
using namespace std::chrono_literals;
constexpr std::uint64_t GiB = 1024ull * 1024 * 1024;
enum class Power { unknown, ac, battery };
enum class State { startup_hold, normal, limited, protect, stop_latched };
enum class Reason { preflight, healthy, power, sensor, temperature, ram, commit, disk, persistent_protect, clock_gap };
struct Sample {
    Power power = Power::unknown;
    std::optional<double> cpu_c; // verified CPU die/package reading only
    std::optional<std::uint64_t> ram, commit, disk; // available bytes
    std::optional<unsigned> charge;
    bool battery_critical = false;
};
struct Result {
    State state;
    Reason reason;
    bool normal_work;
    bool optional_work;
    bool request_stop;
};
class Policy {
    struct Dwell {
        std::optional<Time> since;
        bool reached(bool active, Time now, Clock::duration duration) {
            if (!active) { since.reset(); return false; }
            if (!since) since = now;
            return now - *since >= duration;
        }
        void reset() { since.reset(); }
    };
    std::optional<Time> last_, ac_since_, protect_since_, last_valid_, last_preflight_sample_;
    Dwell hot_, very_hot_, low_ram_, very_low_ram_, low_commit_, very_low_commit_, unknown_power_, recover_;
    State state_ = State::startup_hold;
    Reason reason_ = Reason::preflight;
    unsigned samples_ = 0;
    bool live_ = false;
    bool latched_ = false;
    double limit_;
    static bool valid_cpu(const Sample& s) {
        return s.cpu_c && std::isfinite(*s.cpu_c) && *s.cpu_c >= 0 && *s.cpu_c <= 150;
    }
    void stop(Reason reason) { latched_ = true; state_ = State::stop_latched; reason_ = reason; }
    void reset_dwell() {
        hot_.reset(); very_hot_.reset(); low_ram_.reset(); very_low_ram_.reset();
        low_commit_.reset(); very_low_commit_.reset(); unknown_power_.reset(); recover_.reset();
    }
    Result result() const {
        return {state_, reason_, state_ == State::normal || state_ == State::limited,
                state_ == State::normal, latched_};
    }
public:
    // Default is the conservative 100 C CPU profile. Lower verified OEM limit wins.
    explicit Policy(double verified_limit = 100.0)
        : limit_(std::isfinite(verified_limit) && verified_limit >= 40 && verified_limit <= 100
                     ? verified_limit : 40.0) {}
    bool begin_live(Time now) {
        if (latched_ || live_ || !last_ || now < *last_ || now - *last_ > 1s || !result().normal_work) return false;
        live_ = true;
        return true;
    }
    Result update(Time now, const Sample& s) {
        if (latched_) return result();
        const bool gap = last_ && (now <= *last_ || now - *last_ > 2s);
        if (gap) {
            ac_since_.reset(); samples_ = 0; last_preflight_sample_.reset(); reset_dwell();
            if (live_) { stop(Reason::clock_gap); return result(); }
        }
        last_ = now;
        const bool sensors = valid_cpu(s) && s.ram && s.commit && s.disk;
        if (sensors) last_valid_ = now;
        if (s.power != Power::ac) {
            ac_since_.reset(); samples_ = 0; last_preflight_sample_.reset();
            if (live_ && s.power == Power::battery) { stop(Reason::power); return result(); }
        } else if (!ac_since_) ac_since_ = now;
        if (live_ && unknown_power_.reached(s.power == Power::unknown, now, 3s)) {
            stop(Reason::power); return result();
        }
        if (!live_) unknown_power_.reset();
        // Evaluate hard stops even if a different required sensor is missing.
        Reason critical = Reason::healthy;
        if (s.battery_critical || (s.charge && *s.charge <= 10)) critical = Reason::power;
        else if (valid_cpu(s) && *s.cpu_c >= limit_ - 5) critical = Reason::temperature;
        else if (s.ram && *s.ram < GiB) critical = Reason::ram;
        else if (s.commit && *s.commit < GiB) critical = Reason::commit;
        else if (s.disk && *s.disk < 2 * GiB) critical = Reason::disk;
        if (critical != Reason::healthy) {
            if (live_) stop(critical);
            else { state_ = State::startup_hold; reason_ = critical; samples_ = 0; last_preflight_sample_.reset(); ac_since_.reset(); }
            return result();
        }
        const bool thermal_limit = hot_.reached(valid_cpu(s) && *s.cpu_c >= limit_ - 15, now, 10s);
        const bool thermal_protect = very_hot_.reached(valid_cpu(s) && *s.cpu_c >= limit_ - 10, now, 5s);
        const bool ram_limit = low_ram_.reached(s.ram && *s.ram < 4 * GiB, now, 5s);
        const bool ram_protect = very_low_ram_.reached(s.ram && *s.ram < 2 * GiB, now, 3s);
        const bool commit_limit = low_commit_.reached(s.commit && *s.commit < 4 * GiB, now, 5s);
        const bool commit_protect = very_low_commit_.reached(s.commit && *s.commit < 2 * GiB, now, 3s);
        State desired = State::normal;
        Reason reason = Reason::healthy;
        auto elevate = [&](State level, Reason why) {
            if (level > desired) { desired = level; reason = why; }
        };
        if (thermal_limit) elevate(State::limited, Reason::temperature);
        if (ram_limit) elevate(State::limited, Reason::ram);
        if (commit_limit) elevate(State::limited, Reason::commit);
        if (s.disk && *s.disk < 10 * GiB) elevate(State::limited, Reason::disk);
        if (thermal_protect) elevate(State::protect, Reason::temperature);
        if (ram_protect) elevate(State::protect, Reason::ram);
        if (commit_protect) elevate(State::protect, Reason::commit);
        if (s.disk && *s.disk < 5 * GiB) elevate(State::protect, Reason::disk);
        if (s.power != Power::ac) elevate(State::protect, Reason::power);
        // Conservative initial policy: missing required data blocks work immediately.
        if (!sensors) elevate(State::protect, Reason::sensor);
        if (live_ && !sensors && (!last_valid_ || now - *last_valid_ >= 15s)) {
            stop(Reason::sensor); return result();
        }
        if (!live_) {
            const bool preflight = sensors && s.power == Power::ac &&
                *s.cpu_c < limit_ - 10 && *s.ram >= 2 * GiB &&
                *s.commit >= 2 * GiB && *s.disk >= 5 * GiB;
            if (preflight) {
                if (!last_preflight_sample_ || now - *last_preflight_sample_ >= 1s) {
                    if (samples_ < 10) ++samples_;
                    last_preflight_sample_ = now;
                }
            } else { samples_ = 0; last_preflight_sample_.reset(); }
            if (!preflight || !ac_since_ || now - *ac_since_ < 30s || samples_ < 10 || desired == State::protect) {
                state_ = State::startup_hold;
                reason_ = !sensors ? Reason::sensor : s.power != Power::ac ? Reason::power : Reason::preflight;
                return result();
            }
            state_ = desired; reason_ = reason;
            return result();
        }
        if (desired > state_) { state_ = desired; reason_ = reason; recover_.reset(); }
        const bool safe = sensors && s.power == Power::ac &&
            *s.cpu_c < limit_ - 20 && *s.ram >= 5 * GiB &&
            *s.commit >= 5 * GiB && *s.disk >= 12 * GiB;
        if (desired < state_ && recover_.reached(safe, now, 60s)) {
            state_ = state_ == State::protect ? State::limited : State::normal;
            reason_ = state_ == State::normal ? Reason::healthy : reason_;
            recover_.reset();
        } else if (desired >= state_) recover_.reset();
        if (state_ == State::protect) {
            if (!protect_since_) protect_since_ = now;
            // Until a verified load-reduction interface exists, stop rather than
            // pretending a pause succeeded.
            if (now - *protect_since_ >= 10s) stop(Reason::persistent_protect);
        } else protect_since_.reset();
        return result();
    }
};
constexpr std::string_view name(State s) {
    switch (s) {
    case State::startup_hold: return "STARTUP_HOLD";
    case State::normal: return "NORMAL";
    case State::limited: return "LIMITED";
    case State::protect: return "PROTECT";
    case State::stop_latched: return "STOP_LATCHED";
    }
    return "UNKNOWN";
}
constexpr std::string_view name(Reason r) {
    switch (r) {
    case Reason::preflight: return "preflight";
    case Reason::healthy: return "healthy";
    case Reason::power: return "power";
    case Reason::sensor: return "required sensor unavailable";
    case Reason::temperature: return "CPU temperature";
    case Reason::ram: return "physical RAM";
    case Reason::commit: return "system commit";
    case Reason::disk: return "disk space";
    case Reason::persistent_protect: return "persistent protection";
    case Reason::clock_gap: return "clock/sample gap";
    }
    return "unknown";
}
} // namespace stasi::guard
