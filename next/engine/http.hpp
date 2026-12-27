// Python owns the socket lifetime, HTTP parser and constant-time credential checks.
#pragma once
#ifndef _WIN32
#include <sys/socket.h>
#include <netinet/in.h>
#endif

namespace http_host {
bool local(const Byte* ip) noexcept {
    return ip[0]==127 && ip[1]==0 && ip[2]==0 && ip[3]==1;
}
bool lan(const Byte* ip) noexcept {
    return ip[0]==10 || (ip[0]==172 && ip[1]>=16 && ip[1]<=31)
        || (ip[0]==192 && ip[1]==168);
}
#ifdef _WIN32
int socket_error() noexcept { return WSAGetLastError(); }
#else
int socket_error() noexcept { return errno; }
#endif

// Accept a numeric address only. Never listen on a wildcard interface.
API int host_listen(std::intptr_t fd, const Byte* ip, int port, int backlog) noexcept {
    if (!ip || (!local(ip) && !lan(ip)) || port<0 || port>65535 || backlog<1) return -1;
    sockaddr_in address{};
    address.sin_family=AF_INET;
    address.sin_port=htons(static_cast<unsigned short>(port));
    std::memcpy(&address.sin_addr,ip,4);
    const int enabled=1;
#ifdef _WIN32
    const auto sock=static_cast<SOCKET>(fd);
    constexpr int option=SO_EXCLUSIVEADDRUSE;
#else
    const auto sock=static_cast<int>(fd);
    constexpr int option=SO_REUSEADDR;
#endif
    if (setsockopt(sock,SOL_SOCKET,option,reinterpret_cast<const char*>(&enabled),sizeof enabled)
        || ::bind(sock,reinterpret_cast<sockaddr*>(&address),sizeof address)
        || ::listen(sock,backlog)) return socket_error();
    return 0;
}

bool matches(View host, View name, int port, bool bare) noexcept {
    if (name.empty() || !host.starts_with(name)) return false;
    host.remove_prefix(name.size());
    if (host.empty()) return bare;
    char digits[8];
    auto end=std::to_chars(digits,digits+sizeof digits,port).ptr;
    return host.front()==':' && host.substr(1)==View(digits,end-digits);
}

// 0 for a permitted GET, positive body size for POST, negative HTTP error otherwise.
API int host_request(int desktop, const Byte* peer, const char* interface_name, int port,
                     const char* authority, const char* origin, const char* route,
                     int post, int authenticated, int writable, int token_ok,
                     const char* media, int transfer, const char* length, int save_limit) noexcept {
    const View name(interface_name), host(authority), path(route);
    const bool bare=!desktop && (!post || port==80);
    if (!name.empty()) {
        if (desktop || !lan(peer) || !matches(host,name,port,bare)) return -403;
        if (!authenticated) return -401;
    } else if (!local(peer) || !(matches(host,"127.0.0.1",port,bare)
               || (!desktop && matches(host,"localhost",port,bare)))) return -403;
    if (!post) return 0;
    int limit=2048;
    if (desktop) {
        if ((path!="/host" && path!="/control") || transfer) return -403;
        limit=save_limit+16384;
    } else {
        if (!writable) return -405;
        if (path=="/api/campaign") limit=save_limit+1024;
        else if (path=="/api/enemy-settings") limit=16384;
        else if (path=="/api/market" || path=="/api/debug-market" || path=="/api/ground") limit=8192;
        else if (path!="/api/debug" && path!="/api/debug-money") return -405;
    }
    const View source(origin);
    if (!token_ok || !source.starts_with("http://") || source.substr(7)!=host) return -403;
    if (!desktop && (transfer || View(media)!="application/json")) return -415;
    int bytes=0;
    auto end=length+std::strlen(length);
    auto parsed=std::from_chars(length,end,bytes);
    if (parsed.ec!=std::errc{} || parsed.ptr!=end || bytes<=0 || bytes>limit) return -400;
    return bytes;
}
}
