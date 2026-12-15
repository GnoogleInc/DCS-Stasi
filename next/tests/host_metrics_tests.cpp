#include "host_metrics.hpp"
#include "supervisor_core.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks=0;
static void check(bool ok, const char* why) { ++checks; if (!ok) { std::cerr<<why<<'\n'; std::exit(1); } }
static Time at(int t) { return Time{}+std::chrono::seconds(t); }
static Sample host() { return {Power::ac,70,8*GiB,8*GiB,20*GiB,90}; }
static CpuProfile profile() { return {1,"cpu","package",100,true}; }
static StopEvidence evidence() { return {true,false,true,true,false,true}; }
static SupervisorResult tick(SupervisorCore& s,int t,Sample h,StopEvidence e,bool cancel=false) {
    check(s.heartbeat(at(t),t+1,true),"heartbeat");
    auto q=s.sensor().issue(at(t)); check(q.has_value(),"query");
    check(s.sensor().accept(at(t),{*q,"cpu","package",70},true),"reply");
    return s.tick(at(t),h,e,cancel);
}
int main() {
    Sample h;
    normalize_power(h,1,8,100); check(h.power==Power::ac && h.charge==100 && !h.battery_critical,"charging AC");
    normalize_power(h,0,4,55); check(h.power==Power::battery && h.charge==55 && h.battery_critical,"critical flag overrides percent");
    normalize_power(h,1,12,255); check(h.power==Power::ac && !h.charge && h.battery_critical,"critical charging unknown percent");
    normalize_power(h,255,255,99); check(h.power==Power::unknown && !h.charge && !h.battery_critical,"unknown flag is not bitmask");
    normalize_power(h,1,128,0); check(h.power==Power::ac && !h.charge && !h.battery_critical,"no battery");
    normalize_power(h,2,0,101); check(h.power==Power::unknown && !h.charge,"invalid AC and percent");
    check(commit_headroom(100,25,4096)==75*4096,"commit conversion");
    check(commit_headroom(100,100,4096)==0,"zero headroom");
    check(!commit_headroom(10,11,4096),"inverted counters");
    check(!commit_headroom(100,0,0),"invalid page size");
    check(!commit_headroom(UINT64_MAX,0,4096),"overflow");
    {
        SupervisorCore s(profile()); auto e=evidence(); e.owned_process=false;
        for(int t=0;t<=30;++t) tick(s,t,host(),e);
        check(!s.begin_live(at(30)),"unowned process cannot enter live");
        e.owned_process=true;e.exited=true;tick(s,31,host(),e);
        check(!s.begin_live(at(31)),"exited process cannot enter live");
        e.exited=false;tick(s,32,host(),e);
        check(s.begin_live(at(32)),"fresh retained ownership");
        h=host();h.battery_critical=true;
        auto r=tick(s,33,h,e);
        check(r.stop.action==StopAction::close && r.stop.work_revoked && s.allowed_classes(at(33))==0,"critical battery closes even on AC");
    }
    {
        SupervisorCore s(profile());
        for(int t=0;t<=31;++t) tick(s,t,host(),evidence(),t==30);
        check(!s.begin_live(at(31)),"owner cancellation is permanent for instance");
    }
    {
        Policy p; h=host();
        for(int t=0;t<30;++t) p.update(at(t),h);
        h.charge=10;check(!p.update(at(30),h).normal_work,"critical charge blocks preflight");
        h=host();for(int t=31;t<=60;++t) check(!p.update(at(t),h).normal_work,"fresh AC dwell required");
        check(p.update(at(61),h).normal_work,"fresh dwell completes");
    }
    std::cout<<checks<<" host telemetry and startup assertions passed\n";
}
