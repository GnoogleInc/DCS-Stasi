#pragma once
#include "guard_policy.hpp"
#include <limits>

namespace stasi::guard {
// Pure normalization of documented Win32 SYSTEM_POWER_STATUS values.
// Unknown charge never becomes a safe checkpoint reading.
inline void normalize_power(Sample& s, unsigned ac, unsigned flags, unsigned percent) {
    s.power = ac == 1 ? Power::ac : ac == 0 ? Power::battery : Power::unknown;
    s.charge.reset();
    s.battery_critical = false;
    // 255 means unknown, 128 means no system battery. Neither is a bitmask
    // from which critical state or charge can safely be inferred.
    if (flags <= 15) {
        s.battery_critical = (flags & 4u) != 0;
        if (percent <= 100) s.charge = percent;
    }
}
inline std::optional<std::uint64_t> commit_headroom(std::uint64_t limit_pages,
        std::uint64_t used_pages, std::uint64_t page_bytes) {
    if (limit_pages < used_pages || !page_bytes) return std::nullopt;
    const auto free_pages = limit_pages - used_pages;
    if (free_pages > std::numeric_limits<std::uint64_t>::max() / page_bytes) return std::nullopt;
    return free_pages * page_bytes;
}
} // namespace stasi::guard
