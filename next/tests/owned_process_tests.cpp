#include "owned_process.hpp"
#include <iostream>
#include <string>
int main(int argc, char** argv) {
    if (argc == 2 && std::string(argv[1]) == "--child") { Sleep(3000); return 0; }
    wchar_t path[32768]{};
    DWORD n = GetModuleFileNameW(nullptr, path, 32768);
    if (!n || n >= 32768) return 1;
    auto child = stasi::guard::OwnedProcess::spawn(std::filesystem::path(path), L"--child");
    if (!child || !child->identity_verified() || child->exited()) return 2;
    if (child->terminate_once(false, true) || child->terminate_once(true, false)) return 3;
    if (!child->terminate_once(true, true) || !child->wait_exit(5000) ||
        child->terminate_once(true, true)) return 4;
    std::cout << "Owned harmless child process verified; unauthorised termination denied\n";
}
