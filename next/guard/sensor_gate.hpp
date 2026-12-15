#pragma once
#include "guard_policy.hpp"
#include <string>
#include <utility>

namespace stasi::guard {
// A provider is approved locally for one exact CPU and sensor identity.
// Transport authentication is an external prerequisite, not inferred from IDs.
struct CpuProfile {
    std::uint64_t provider_epoch;
    std::string cpu_id, sensor_id;
    double limit_c;
    bool approved;
};
struct SensorRequest { std::uint64_t epoch, id; };
struct SensorReply {
    SensorRequest request;
    std::string_view cpu_id, sensor_id;
    std::optional<double> celsius;
};
class SensorGate {
    CpuProfile profile_;
    std::uint64_t next_ = 0;
    std::optional<Time> issued_;
    std::optional<double> value_;
    bool answered_ = false;
public:
    explicit SensorGate(CpuProfile profile) : profile_(std::move(profile)) {}
    bool configured() const {
        return profile_.approved && profile_.provider_epoch && !profile_.cpu_id.empty() &&
            !profile_.sensor_id.empty() && std::isfinite(profile_.limit_c) &&
            profile_.limit_c >= 40 && profile_.limit_c <= 100;
    }
    double limit() const { return profile_.limit_c; }
    std::optional<SensorRequest> issue(Time now) {
        if (!configured() || next_ == UINT64_MAX) return {};
        if (issued_ && (now < *issued_ || now - *issued_ < 1s ||
            (!answered_ && now - *issued_ < 2s))) return {};
        issued_ = now; answered_ = false; value_.reset();
        return SensorRequest{profile_.provider_epoch, ++next_};
    }
    bool accept(Time now, const SensorReply& r, bool authenticated) {
        if (!configured() || !authenticated || !issued_ || answered_ ||
            now < *issued_ || now - *issued_ >= 2s ||
            r.request.epoch != profile_.provider_epoch || r.request.id != next_ ||
            r.cpu_id != profile_.cpu_id || r.sensor_id != profile_.sensor_id) return false;
        answered_ = true;
        if (r.celsius && std::isfinite(*r.celsius) && *r.celsius >= 0 && *r.celsius <= 150)
            value_ = r.celsius;
        return true; // receipt accepted; missing value is still unknown
    }
    std::optional<double> consume(Time now) {
        if (!issued_ || now < *issued_ || now - *issued_ >= 2s) { value_.reset(); return {}; }
        return std::exchange(value_, std::nullopt);
    }
};
} // namespace stasi::guard
