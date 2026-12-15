#include "monitor_loop.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks=0;
static void check(bool ok,const char* msg){++checks;if(!ok){std::cerr<<msg<<'\n';std::exit(1);}}
static Time at(int ms){return Time{}+std::chrono::milliseconds(ms);}
static Sample host(){return {Power::ac,70,8*GiB,8*GiB,20*GiB,90};}
static StopEvidence evidence(){return {true,false,true,true,false,true};}
static CpuProfile profile(){return {1,"cpu","package",100,true};}
static HostObservation obs(int t,std::uint64_t seq){return {seq,at(t),at(t),host()};}
static void input(MonitorLoop& m,int t,std::uint64_t seq){
    check(m.heartbeat(at(t),seq,true),"heartbeat");
    auto q=m.sensor().issue(at(t));check(q.has_value(),"request");
    check(m.sensor().accept(at(t),{*q,"cpu","package",70},true),"sensor");
}
static auto verify=[](){return true;};
static auto none=[](StopAction){std::abort();return false;};
static void ready(MonitorLoop& m){
    for(int i=0;i<=30;++i){input(m,i*1000,i+1);auto r=m.poll(at(i*1000),obs(i*1000,i+1),evidence(),false,verify,none);check(r&&r->host_fresh,"fresh");}
    check(m.begin_live(at(30000)),"live");
}
int main(){
    {
        MonitorLoop m(profile());
        auto r=m.poll(at(0),obs(0,1),evidence(),false,verify,none);check(r&&r->host_fresh,"first sample");
        check(!m.poll(at(500),obs(500,2),evidence(),false,verify,none),"no oversampling");
        r=m.poll(at(1000),obs(0,1),evidence(),false,verify,none);check(r&&!r->host_fresh,"replay rejected");
        r=m.poll(at(2000),obs(0,3),evidence(),false,verify,none);check(r&&!r->host_fresh,"stale rejected");
        r=m.poll(at(3000),obs(4000,4),evidence(),false,verify,none);check(r&&!r->host_fresh,"future rejected");
        r=m.poll(at(4000),obs(4000,4),evidence(),false,verify,none);check(r&&!r->host_fresh,"invalid identity consumed");
        r=m.poll(at(5000),obs(5000,5),evidence(),false,verify,none);check(r&&r->host_fresh,"new valid reading");
        r=m.poll(at(4999),obs(4999,6),evidence(),false,verify,none);check(r.has_value(),"rollback not deferred");
        check(!m.begin_live(at(5000))&&m.allowed_classes(at(5000))==0,"rollback fences startup");
    }
    {
        MonitorLoop m(profile());ready(m);
        check(m.allowed_classes(at(30001))==3,"healthy permission");
        int calls=0;auto submit=[&](StopAction a){++calls;check(a==StopAction::close,"no checkpoint with missing host");return true;};
        input(m,31000,32);
        auto r=m.poll(at(31000),std::nullopt,evidence(),false,verify,submit);
        check(r&&!r->host_fresh&&m.allowed_classes(at(31000))==0,"missing host immediately revokes work");
        for(int i=32;i<=34;++i){input(m,i*1000,i+1);r=m.poll(at(i*1000),std::nullopt,evidence(),false,verify,submit);}
        check(r->result.supervisor.stop.action==StopAction::close&&calls==1,"unknown power deadline still runs");
        check(!m.begin_live(at(34000)),"no restart");
    }
    {
        MonitorLoop m(profile());ready(m);
        int calls=0;auto submit=[&](StopAction a){++calls;check(a==StopAction::close,"owner stop without new CPU reading closes");return true;};
        auto r=m.poll(at(30100),obs(30100,32),evidence(),true,verify,submit);
        // No fresh independent CPU reading on this sub-second tick: checkpoint denied.
        check(r&&r->result.supervisor.stop.work_revoked&&m.allowed_classes(at(30100))==0,"owner stop bypasses cadence");
        check(calls==1,"one immediate action");
    }
    std::cout<<checks<<" monitoring loop assertions passed\n";
}
