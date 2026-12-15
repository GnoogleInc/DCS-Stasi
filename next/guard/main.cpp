#include "guard_policy.hpp"
#include <filesystem>
#include <iostream>
#include <string>
#include <thread>
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#endif
using namespace stasi::guard;
static Sample read_host(const std::filesystem::path& volume) {
    Sample s;
#ifdef _WIN32
    SYSTEM_POWER_STATUS power{};
    if (GetSystemPowerStatus(&power)) {
        if (power.ACLineStatus == 1) s.power = Power::ac;
        else if (power.ACLineStatus == 0) s.power = Power::battery;
        if (power.BatteryLifePercent <= 100) s.charge = power.BatteryLifePercent;
    }
    MEMORYSTATUSEX memory{};
    memory.dwLength = sizeof(memory);
    if (GlobalMemoryStatusEx(&memory)) s.ram = memory.ullAvailPhys;
    PERFORMANCE_INFORMATION perf{};
    perf.cb = sizeof(perf);
    if (GetPerformanceInfo(&perf, sizeof(perf)) && perf.CommitLimit >= perf.CommitTotal)
        s.commit = static_cast<std::uint64_t>(perf.CommitLimit - perf.CommitTotal) * perf.PageSize;
#endif
    std::error_code ec;
    auto space = std::filesystem::space(volume, ec);
    if (!ec) s.disk = space.available;
    // Do not substitute ACPI zone temperatures or fabricated sensor data.
    // A verified CPU sensor provider is required before enabling live mode.
    return s;
}
int main(int argc, char** argv) {
    if (argc < 2 || argc > 3 || (std::string(argv[1]) != "--probe" && std::string(argv[1]) != "--watch")) {
        std::cerr << "Usage: StasiGuard --probe|--watch [campaign/log volume]\n"
                     "Read-only diagnostics; does not start or stop DCS.\n";
        return 2;
    }
    auto volume = argc == 3 ? std::filesystem::path(argv[2]) : std::filesystem::current_path();
    const bool watch = std::string(argv[1]) == "--watch";
    Policy policy;
    do {
    const auto start = Clock::now();
    const auto s = read_host(volume);
    const auto r = policy.update(Clock::now(), s);
    std::cout << "power=" << (s.power == Power::ac ? "AC" : s.power == Power::battery ? "BATTERY" : "UNKNOWN") << '\n';
    auto metric = [](const char* key, const auto& v) {
        std::cout << key << '=';
        if (v) std::cout << *v; else std::cout << "UNKNOWN";
        std::cout << '\n';
    };
    metric("charge_percent", s.charge);
    metric("available_ram_bytes", s.ram);
    metric("available_commit_bytes", s.commit);
    metric("available_disk_bytes", s.disk);
    metric("verified_cpu_c", s.cpu_c);
    std::cout << "state=" << name(r.state) << "\nreason=" << name(r.reason)
              << "\nnormal_work=" << (r.normal_work ? "true" : "false")
              << "\nprotection_operational=false\n";
    std::cout << std::flush;
    if (watch) std::this_thread::sleep_until(start + 5s);
    } while (watch);
    return 0; // probe itself succeeded; never interpret as launch permission
}
