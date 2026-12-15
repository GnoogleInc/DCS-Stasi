#include "host_metrics.hpp"
#include "host_acquisition.hpp"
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
        normalize_power(s, power.ACLineStatus, power.BatteryFlag, power.BatteryLifePercent);
    }
    MEMORYSTATUSEX memory{};
    memory.dwLength = sizeof(memory);
    if (GlobalMemoryStatusEx(&memory)) s.ram = memory.ullAvailPhys;
    PERFORMANCE_INFORMATION perf{};
    perf.cb = sizeof(perf);
    if (GetPerformanceInfo(&perf, sizeof(perf)))
        s.commit = commit_headroom(perf.CommitLimit, perf.CommitTotal, perf.PageSize);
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
    // Unapproved profile: diagnostics only, no sensor/peer or process actions.
    MonitorLoop monitor(CpuProfile{0,"","",100,false});
    HostAcquisition acquisition([volume] { return read_host(volume); });
    acquisition.request();
    do {
    // Give the single outstanding query one second; the monitor never waits
    // for the hardware call itself, even in probe mode.
    std::this_thread::sleep_for(1s);
    const auto observation = acquisition.take();
    const auto completed = Clock::now();
    const auto tick = monitor.poll(completed, observation,
        StopEvidence{}, false, [] { return false; }, [](StopAction) { return false; });
    if (!tick) {
        if (watch) acquisition.request();
        continue;
    }
    const auto& r = tick->result.supervisor.policy;
    const auto s = tick->host_fresh && observation ? observation->sample : Sample{};
    std::cout << "power=" << (s.power == Power::ac ? "AC" : s.power == Power::battery ? "BATTERY" : "UNKNOWN") << '\n';
    auto metric = [](const char* key, const auto& v) {
        std::cout << key << '=';
        if (v) std::cout << *v; else std::cout << "UNKNOWN";
        std::cout << '\n';
    };
    metric("charge_percent", s.charge);
    std::cout << "battery_critical_flag=" << (s.battery_critical ? "true" : "not_reported") << '\n';
    metric("available_ram_bytes", s.ram);
    metric("available_commit_bytes", s.commit);
    metric("available_disk_bytes", s.disk);
    metric("verified_cpu_c", s.cpu_c);
    std::cout << "state=" << name(r.state) << "\nreason=" << name(r.reason)
              << "\nnormal_work=" << (r.normal_work ? "true" : "false")
              << "\nhost_sample_fresh=" << (tick->host_fresh ? "true" : "false")
              << "\nprotection_operational=false\n";
    std::cout << std::flush;
    if (watch) acquisition.request();
    } while (watch);
    return 0; // probe itself succeeded; never interpret as launch permission
}
