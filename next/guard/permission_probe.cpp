// Diagnostic child: never grants work and never controls another process.
#include "permission_wire.hpp"
#include <iostream>
#include <vector>
#include <string_view>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif
using namespace stasi::guard;
using namespace stasi::guard::wire;
int main(int argc, char** argv) {
    const bool stream=argc==2 && std::string_view(argv[1])=="--stream";
    if (argc!=1 && !stream) return 2;
#ifdef _WIN32
    if (_setmode(_fileno(stdin),_O_BINARY)==-1 || _setmode(_fileno(stdout),_O_BINARY)==-1) return 2;
#endif
    Key key{};
    std::array<unsigned char,25> header{};
    auto read=[](auto& a){return bool(std::cin.read(reinterpret_cast<char*>(a.data()),a.size()));};
    if (!read(key) || !read(header) || (stream ? header[24]!=0 : (header[24]<1 || header[24]>16))) return 3;
    std::size_t pos=0;
    auto u64=[&]{std::uint64_t v=0;for(int i=0;i<8;++i)v=(v<<8)|header[pos++];return v;};
    Binding binding{u64(),u64(),u64()};
    Receiver receiver(key,binding,true);
    if (stream) {
        // Bounded lifetime; clean EOF only between complete messages.
        for (unsigned i=1;i<=4096;++i) {
            if (std::cin.peek()==std::char_traits<char>::eof()) return std::cin.eof() ? 0 : 3;
            Packet packet{};
            if (!read(packet)) return 3;
            auto q=receiver.receive(packet);
            if (!q || q->challenge!=i) return 3;
            auto p=encode(key,Frame{Kind::permit,binding,i,q->challenge,i,1,1,0});
            if (!p) return 3;
            std::cout.write(reinterpret_cast<const char*>(p->data()),p->size());
            std::cout.flush();
            if (!std::cout) return 4;
        }
        return std::cin.get()==std::char_traits<char>::eof() && std::cin.eof() ? 0 : 3;
    }
    std::vector<Packet> replies;
    for (unsigned i=1;i<=header[24];++i) {
        Packet packet{};
        if (!read(packet)) return 3;
        auto q=receiver.receive(packet);
        if (!q || q->challenge!=i) return 3;
        auto p=encode(key,Frame{Kind::permit,binding,i,q->challenge,i,1,1,0});
        if (!p) return 3;
        replies.push_back(*p);
    }
    if (std::cin.get()!=std::char_traits<char>::eof() || !std::cin.eof()) return 3;
    // No partial successful batch on malformed input.
    for (const auto& p:replies) std::cout.write(reinterpret_cast<const char*>(p.data()),p.size());
    std::cout.flush();
    return std::cout ? 0 : 4;
}
