#pragma once
#include "permission_issuer.hpp"
#include <array>
#include <span>
#include <climits>
#ifdef _WIN32
#include <windows.h>
#include <bcrypt.h>
#else
#include <openssl/hmac.h>
#endif

namespace stasi::guard::wire {
// Diagnostic permission subprotocol, not the production STAS transport.
// Keys must be provisioned out of band for one pair and never reused.
using Key = std::array<unsigned char,32>;
using Packet = std::array<unsigned char,112>;
using Tag = std::array<unsigned char,32>;
enum class Kind : unsigned char { challenge=1, permit=2, restrict=3, fence=4 };
struct Frame {
    Kind kind;
    Binding binding;
    std::uint64_t transport, challenge, permit, power, safety;
    unsigned classes;
    bool operator==(const Frame&) const = default;
};
inline std::optional<Tag> mac(const Key& key, std::span<const unsigned char> bytes) {
    Tag tag{};
#ifdef _WIN32
    BCRYPT_ALG_HANDLE alg=nullptr;
    BCRYPT_HASH_HANDLE hash=nullptr;
    if (bytes.size()>ULONG_MAX || BCryptOpenAlgorithmProvider(&alg,BCRYPT_SHA256_ALGORITHM,nullptr,BCRYPT_ALG_HANDLE_HMAC_FLAG)<0) return {};
    auto status=BCryptCreateHash(alg,&hash,nullptr,0,const_cast<PUCHAR>(key.data()),static_cast<ULONG>(key.size()),0);
    if(status>=0) status=BCryptHashData(hash,const_cast<PUCHAR>(bytes.data()),static_cast<ULONG>(bytes.size()),0);
    if(status>=0) status=BCryptFinishHash(hash,tag.data(),static_cast<ULONG>(tag.size()),0);
    if(hash) BCryptDestroyHash(hash);
    BCryptCloseAlgorithmProvider(alg,0);
    if(status<0) return {};
#else
    unsigned int length=0;
    if(!HMAC(EVP_sha256(),key.data(),static_cast<int>(key.size()),bytes.data(),bytes.size(),tag.data(),&length) || length!=tag.size()) return {};
#endif
    return tag;
}
inline bool valid(const Frame& f) {
    if(!f.binding.guard || !f.binding.session || !f.binding.receiver || !f.transport || (f.classes&~3u) || f.classes==2u) return false;
    switch(f.kind) {
    case Kind::challenge: return f.challenge && !f.permit && !f.power && !f.safety && !f.classes;
    case Kind::permit: return f.challenge && f.permit && f.power && f.safety;
    case Kind::restrict: return !f.challenge && !f.permit && f.power && f.safety && !f.classes;
    case Kind::fence: return !f.challenge && !f.permit && !f.power && !f.safety && !f.classes;
    default: return false;
    }
}
inline constexpr std::array<unsigned char,8> magic{'S','T','P','E','R','M','1',0};
inline std::optional<Packet> encode(const Key& key,const Frame& f) {
    if(!valid(f)) return {};
    Packet p{};
    std::copy(magic.begin(),magic.end(),p.begin());
    p[8]=static_cast<unsigned char>(f.kind); p[9]=static_cast<unsigned char>(f.classes);
    std::size_t i=16;
    for(auto v:{f.binding.guard,f.binding.session,f.binding.receiver,f.transport,f.challenge,f.permit,f.power,f.safety})
        for(int shift=56;shift>=0;shift-=8) p[i++]=static_cast<unsigned char>(v>>shift);
    auto tag=mac(key,std::span<const unsigned char>(p.data(),80));
    if(!tag) return {};
    std::copy(tag->begin(),tag->end(),p.begin()+80);
    return p;
}
inline std::optional<Frame> decode(const Key& key,std::span<const unsigned char> p) {
    if(p.size()!=112) return {};
    auto tag=mac(key,p.first(80));
    if(!tag) return {};
    unsigned diff=0;
    for(std::size_t i=0;i<32;++i) diff|=(*tag)[i]^p[80+i];
    if(diff || !std::equal(magic.begin(),magic.end(),p.begin())) return {};
    for(std::size_t i=10;i<16;++i) if(p[i]) return {};
    std::size_t i=16;
    auto read=[&]{std::uint64_t v=0; for(int n=0;n<8;++n) v=(v<<8)|p[i++]; return v;};
    Frame f{static_cast<Kind>(p[8]),{read(),read(),read()},read(),read(),read(),read(),read(),p[9]};
    if(!valid(f)) return {};
    return f;
}
// One ordered connection per direction. Any malformed, wrong-role, wrong-pair,
// missing or repeated frame permanently closes this receiver. No resync.
class Receiver {
    Key key_;
    Binding binding_;
    bool guard_side_, fenced_=false;
    std::uint64_t last_=0;
public:
    Receiver(Key key,Binding binding,bool guard_side):key_(key),binding_(binding),guard_side_(guard_side) {}
    bool fenced() const { return fenced_; }
    std::optional<Frame> receive(std::span<const unsigned char> bytes) {
        if(fenced_) return {};
        auto f=decode(key_,bytes);
        if(!f || f->binding!=binding_ || last_==UINT64_MAX || f->transport!=last_+1 ||
            (guard_side_!=(f->kind==Kind::challenge))) { fenced_=true; return {}; }
        last_=f->transport;
        if(f->kind==Kind::fence) fenced_=true;
        return f;
    }
};
} // namespace stasi::guard::wire
