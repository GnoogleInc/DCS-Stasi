#include "permission_wire.hpp"
#include <cstdlib>
#include <iostream>
#include <string>
using namespace stasi::guard;
using namespace stasi::guard::wire;
static int checks=0;
static void check(bool ok,const char* why){++checks;if(!ok){std::cerr<<why<<'\n';std::exit(1);}}
static std::string hex(const Packet& p){std::string s;for(auto v:p){s+="0123456789abcdef"[v>>4];s+="0123456789abcdef"[v&15];}return s;}
int main(){
    Key key{};for(unsigned i=0;i<key.size();++i)key[i]=i;
    Binding b{1,2,3};
    Frame f{Kind::permit,b,1,7,9,11,13,3};
    auto p=encode(key,f);check(p.has_value(),"encode");
    check(hex(*p)=="53545045524d31000203000000000000000000000000000100000000000000020000000000000003000000000000000100000000000000070000000000000009000000000000000b000000000000000dc188912693f976f11c86a7861768d075032fd43f43b70ce9b88fe1a5fd4f0cf0","Python HMAC vector");
    check(decode(key,*p)==f,"roundtrip");
    for(unsigned i=0;i<p->size();++i){auto bad=*p;bad[i]^=1;check(!decode(key,bad),"tamper");}
    check(!decode(key,std::span<const unsigned char>(p->data(),111)),"short");
    auto wrong=key;wrong[0]^=1;check(!decode(wrong,*p),"wrong key");
    auto bad=f;bad.classes=2;check(!encode(key,bad),"optional without normal");
    bad=f;bad.power=0;check(!encode(key,bad),"missing revision");
    bad=f;bad.kind=Kind::challenge;check(!encode(key,bad),"mixed kind");
    Receiver receiver(key,b,false);check(receiver.receive(*p)==f,"first permit");
    check(!receiver.receive(*p)&&receiver.fenced(),"replay fences");
    f.transport=2;p=encode(key,f);check(!receiver.receive(*p),"no revival");
    Receiver gap(key,b,false);check(!gap.receive(*p)&&gap.fenced(),"gap fences");
    Receiver guard(key,b,true);f={Kind::challenge,b,1,1,0,0,0,0};p=encode(key,f);
    check(guard.receive(*p)==f,"challenge accepted");
    Receiver reflect(key,b,false);check(!reflect.receive(*p)&&reflect.fenced(),"direction bound");
    Receiver other(key,{1,2,4},true);check(!other.receive(*p)&&other.fenced(),"binding bound");
    Receiver stop(key,b,false);f={Kind::restrict,b,1,0,0,2,3,0};p=encode(key,f);
    check(stop.receive(*p)==f,"restriction");
    f={Kind::fence,b,2,0,0,0,0,0};p=encode(key,f);
    check(stop.receive(*p)==f&&stop.fenced(),"terminal fence");
    f={Kind::permit,b,3,1,1,2,3,3};check(!stop.receive(*encode(key,f)),"terminal no grant");
    // Even correctly authenticated noncanonical reserved bytes must be rejected.
    p=encode(key,f);(*p)[10]=1;auto tag=mac(key,std::span<const unsigned char>(p->data(),80));
    std::copy(tag->begin(),tag->end(),p->begin()+80);check(!decode(key,*p),"reserved bytes");
    std::cout<<checks<<" authenticated permission wire assertions passed\n";
}
