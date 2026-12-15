#include "supervisor_driver.hpp"
#include <cstdlib>
#include <iostream>
#include <stdexcept>
using namespace stasi::guard;
static int checks=0;
static void check(bool b,const char* msg){++checks;if(!b){std::cerr<<msg<<'\n';std::exit(1);}}
static Time at(int t){return Time{}+std::chrono::seconds(t);}
static Sample host(){return {Power::ac,70,8*GiB,8*GiB,20*GiB,90};}
static StopEvidence evidence(){return {true,false,true,true,false,true};}
static CpuProfile profile(){return {1,"cpu","package",100,true};}
static void input(SupervisorDriver& d,int t){
    check(d.heartbeat(at(t),t+1,true),"heartbeat");
    auto q=d.sensor().issue(at(t));check(q.has_value(),"request");
    check(d.sensor().accept(at(t),{*q,"cpu","package",70},true),"reading");
}
static void ready(SupervisorDriver& d){
    for(int t=0;t<=30;++t){input(d,t);auto r=d.step(at(t),host(),evidence(),false,[]{return true;},[](auto){std::abort();return false;});check(r.supervisor.policy.normal_work==(t==30),"preflight");}
    check(d.begin_live(at(30)),"live");
}
int main(){
    {
        Watchdog w;check(w.observe(at(10),1),"initial heartbeat");
        check(w.expired(at(9)),"rollback expires");
        check(w.expired(at(10))&&!w.observe(at(11),2),"rollback permanently fences");
    }
    {
        Watchdog w;check(w.observe(at(10),1),"initial heartbeat");
        check(!w.observe(at(13),1),"late duplicate expires");
        check(w.expired(at(11))&&!w.observe(at(11),2),"observed expiry cannot revive");
    }
    for(int mode=0;mode<4;++mode){
        SupervisorDriver d(profile());ready(d);int calls=0;
        auto h=host();h.power=Power::battery;
        auto e=evidence();
        auto verify=[&]{return mode!=1;};
        auto submit=[&](StopAction a){++calls;check(a==StopAction::checkpoint||a==StopAction::close,"only expected action");if(mode==2)throw std::runtime_error("fixture");return mode!=3;};
        input(d,31);auto r=d.step(at(31),h,e,false,verify,submit);
        check(r.supervisor.stop.action==StopAction::checkpoint&&d.allowed_classes(at(31))==0,"revoke before action");
        check(r.submission==(mode==0?Submission::submitted:mode==1?Submission::denied:Submission::uncertain),"submission classified");
        check(r.supervisor.stop.save==SaveOutcome::unknown,"no inferred save");
        for(int t=32;t<=41;++t){input(d,t);r=d.step(at(t),h,e,false,verify,submit);}
        check(r.supervisor.stop.action==StopAction::close,"checkpoint deadline");
        check(calls==(mode==1?0:2),"one attempt per action");
        check(d.attempted(StopAction::checkpoint)!=(Submission::not_attempted),"attempt retained");
        e.exited=true;input(d,42);r=d.step(at(42),h,e,false,verify,submit);
        check(r.supervisor.stop.phase==StopPhase::exited&&r.supervisor.stop.save==SaveOutcome::unknown,"observed exit not save");
        check(!d.begin_live(at(42)),"no restart");
    }
    {
        SupervisorDriver d(profile());ready(d);auto e=evidence();e.owned_process=false;input(d,31);
        auto r=d.step(at(31),host(),e,false,[]{std::abort();return false;},[](auto){std::abort();return false;});
        check(r.supervisor.stop.phase==StopPhase::manual_stop&&d.allowed_classes(at(31))==0,"no ownership no callback");
    }
    std::cout<<checks<<" supervisor driver assertions passed\n";
}
