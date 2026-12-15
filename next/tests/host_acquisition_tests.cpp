#include "host_acquisition.hpp"
#include <cstdlib>
#include <future>
#include <iostream>
#include <stdexcept>
using namespace stasi::guard;
static int checks=0;
static void check(bool b,const char* msg){++checks;if(!b){std::cerr<<msg<<'\n';std::exit(1);}}
static bool request(HostAcquisition& a){
    auto until=Clock::now()+2s;
    do { if(a.request()) return true; std::this_thread::sleep_for(1ms); } while(Clock::now()<until);
    return false;
}
static std::optional<HostObservation> take(HostAcquisition& a){
    auto until=Clock::now()+2s;
    do { if(auto v=a.take()) return v; std::this_thread::sleep_for(1ms); } while(Clock::now()<until);
    return {};
}
int main(){
    {
        HostAcquisition a([]{Sample s;s.power=Power::ac;return s;});
        check(request(a),"first request");
        auto first=take(a);
        check(first&&first->sequence==1&&first->sample.power==Power::ac,"first response");
        check(first->started<=first->completed&&first->completed<=Clock::now(),"timestamp order");
        check(!a.take(),"single consume");
        check(request(a),"second request");
        auto second=take(a);
        check(second&&second->sequence==2&&second->started>first->started,"fresh identity");
    }
    {
        HostAcquisition a([]()->Sample{throw std::runtime_error("fixture");});
        check(request(a),"throwing reader request");
        auto v=take(a);check(v&&v->sample.power==Power::unknown&&!v->sample.cpu_c,"exception unknown");
    }
    {
        auto entered=std::make_shared<std::promise<void>>();
        auto done=std::make_shared<std::promise<void>>();
        std::promise<void> release;
        auto go=release.get_future().share();
        auto entered_future=entered->get_future();auto done_future=done->get_future();
        auto a=std::make_unique<HostAcquisition>([entered,done,go]{entered->set_value();go.wait();done->set_value();return Sample{};});
        check(request(*a),"blocked request");
        check(entered_future.wait_for(2s)==std::future_status::ready,"reader entered");
        for(int i=0;i<100;++i){check(!a->request(),"no parallel acquisition");check(!a->take(),"no fabricated observation");}
        MonitorLoop m(CpuProfile{0,"","",100,false});
        auto now=Clock::now();
        for(int i=0;i<5;++i){
            auto r=m.poll(now+i*1s,a->take(),StopEvidence{},false,[]{return false;},[](auto){std::abort();return false;});
            check(r&&!r->host_fresh&&m.allowed_classes(now+i*1s)==0,"monitor advances despite blocked reader");
        }
        // Destructor must return while the read is still blocked. CTest has a timeout.
        a.reset();
        check(done_future.wait_for(0ms)==std::future_status::timeout,"closed without waiting for hardware");
        release.set_value();
        check(done_future.wait_for(2s)==std::future_status::ready,"reader safely releases after owner destruction");
    }
    std::cout<<checks<<" independent acquisition assertions passed\n";
}
