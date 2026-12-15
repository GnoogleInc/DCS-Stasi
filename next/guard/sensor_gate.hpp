#pragma once
#include "guard_policy.hpp"
#include <string>
#include <utility>

namespace stasi::guard {
// Provider identity and authentication are external prerequisites.
struct CpuProfile {
    std::uint64_t provider_epoch;
    std::string cpu_id, sensor_id;
    double limit_c;
    bool approved;
    // Existing synthetic fixtures use the legacy receipt path. A qualified
    // provider must opt into acquisition evidence; a cached WMI value is not it.
    bool require_fresh_acquisition = false;
};
struct SensorRequest { std::uint64_t epoch, id; };
struct SensorReply {
    SensorRequest request;
    std::string_view cpu_id, sensor_id;
    std::optional<double> celsius;
};
struct SensorAcquisition {
    SensorReply reply;
    std::uint64_t acquisition_sequence;
    Time started, completed; // trusted local monotonic clock, not wall time
};
class SensorGate {
    CpuProfile profile_;
    std::uint64_t next_ = 0, acquisition_ = 0;
    std::optional<Time> issued_, last_, last_acquired_;
    std::optional<double> value_;
    bool answered_ = false, fenced_ = false;
    bool clock(Time now) {
        if (last_ && now < *last_) { fenced_ = true; value_.reset(); }
        last_ = now;
        return !fenced_;
    }
    bool matches(Time now, const SensorReply& r, bool authenticated) const {
        return configured() && authenticated && issued_ && !answered_ &&
            now >= *issued_ && now - *issued_ < 2s &&
            r.request.epoch == profile_.provider_epoch && r.request.id == next_ &&
            r.cpu_id == profile_.cpu_id && r.sensor_id == profile_.sensor_id;
    }
    bool record(const SensorReply& r) {
        answered_ = true;
        if (r.celsius && std::isfinite(*r.celsius) && *r.celsius >= 0 && *r.celsius <= 150)
            value_ = r.celsius;
        return true; // receipt accepted; missing value is still unknown
    }
public:
    explicit SensorGate(CpuProfile profile) : profile_(std::move(profile)) {}
    bool configured() const {
        return !fenced_ && profile_.approved && profile_.provider_epoch && !profile_.cpu_id.empty() &&
            !profile_.sensor_id.empty() && std::isfinite(profile_.limit_c) &&
            profile_.limit_c >= 40 && profile_.limit_c <= 100;
    }
    double limit() const { return profile_.limit_c; }
    std::optional<SensorRequest> issue(Time now) {
        if (!clock(now) || !configured() || next_ == UINT64_MAX) return {};
        if (issued_ && (now - *issued_ < 1s || (!answered_ && now - *issued_ < 2s))) return {};
        issued_ = now; answered_ = false; value_.reset();
        return SensorRequest{profile_.provider_epoch, ++next_};
    }
    bool accept(Time now, const SensorReply& r, bool authenticated) {
        return clock(now) && !profile_.require_fresh_acquisition && matches(now,r,authenticated) && record(r);
    }
    // Metadata must describe a real new sensor acquisition by a qualified,
    // authenticated provider, not merely the time its cached value was read.
    bool accept_acquired(Time now, const SensorAcquisition& a, bool authenticated) {
        if (!clock(now) || !matches(now,a.reply,authenticated) ||
            a.acquisition_sequence <= acquisition_ || a.started < *issued_ ||
            a.completed < a.started || a.completed > now ||
            (last_acquired_ && a.started <= *last_acquired_)) return false;
        acquisition_ = a.acquisition_sequence;
        last_acquired_ = a.started;
        return record(a.reply);
    }
    std::optional<double> consume(Time now) {
        if (!clock(now) || !issued_ || now - *issued_ >= 2s) { value_.reset(); return {}; }
        return std::exchange(value_, std::nullopt);
    }
};
} // namespace stasi::guard
