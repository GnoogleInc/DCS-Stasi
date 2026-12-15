#pragma once
#ifdef _WIN32
#include <windows.h>
#include <filesystem>
#include <optional>
#include <string>
#include <utility>

namespace stasi::guard {
// Only processes created by this object are eligible for intervention.
// No attach-by-PID, process-name search, job-wide kill or OS shutdown.
class OwnedProcess {
    HANDLE handle_ = nullptr;
    DWORD pid_ = 0;
    FILETIME created_{};
    bool stop_attempted_ = false;
    OwnedProcess(HANDLE h, DWORD id, FILETIME created) : handle_(h), pid_(id), created_(created) {}
public:
    OwnedProcess(const OwnedProcess&) = delete;
    OwnedProcess& operator=(const OwnedProcess&) = delete;
    OwnedProcess(OwnedProcess&& other) noexcept
        : handle_(std::exchange(other.handle_, nullptr)), pid_(other.pid_),
          created_(other.created_), stop_attempted_(other.stop_attempted_) {}
    OwnedProcess& operator=(OwnedProcess&&) = delete;
    ~OwnedProcess() { if (handle_) CloseHandle(handle_); }
    static std::optional<OwnedProcess> spawn(const std::filesystem::path& executable,
                                             const std::wstring& trusted_arguments) {
        if (!executable.is_absolute() || executable.native().find(L'"') != std::wstring::npos) return {};
        std::wstring cmd = L"\"" + executable.native() + L"\" " + trusted_arguments;
        STARTUPINFOW startup{}; startup.cb = sizeof(startup);
        PROCESS_INFORMATION process{};
        // Launch suspended until the handle and creation identity are recorded.
        if (!CreateProcessW(executable.c_str(), cmd.data(), nullptr, nullptr, FALSE,
                            CREATE_SUSPENDED, nullptr, nullptr, &startup, &process)) return {};
        FILETIME created{}, exited{}, kernel{}, user{};
        if (!GetProcessTimes(process.hProcess, &created, &exited, &kernel, &user) ||
            ResumeThread(process.hThread) == static_cast<DWORD>(-1)) {
            // Abort only the newly created, still-suspended process.
            TerminateProcess(process.hProcess, 1);
            CloseHandle(process.hThread); CloseHandle(process.hProcess); return {};
        }
        CloseHandle(process.hThread);
        return OwnedProcess(process.hProcess, process.dwProcessId, created);
    }
    bool identity_verified() const {
        FILETIME created{}, exited{}, kernel{}, user{};
        return handle_ && GetProcessId(handle_) == pid_ &&
            GetProcessTimes(handle_, &created, &exited, &kernel, &user) &&
            CompareFileTime(&created_, &created) == 0;
    }
    bool exited() const { return identity_verified() && WaitForSingleObject(handle_, 0) == WAIT_OBJECT_0; }
    bool wait_exit(DWORD ms) const { return identity_verified() && WaitForSingleObject(handle_, ms) == WAIT_OBJECT_0; }
    // Only after explicit owner opt-in AND a stop-coordinator escalation.
    bool terminate_once(bool opted_in, bool escalation_authorised) {
        if (!opted_in || !escalation_authorised || stop_attempted_ || !identity_verified() ||
            WaitForSingleObject(handle_, 0) != WAIT_TIMEOUT) return false;
        stop_attempted_ = true;
        return TerminateProcess(handle_, 1) != FALSE;
    }
};
} // namespace stasi::guard
#endif
