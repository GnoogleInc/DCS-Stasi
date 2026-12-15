#include "supervisor_core.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks = 0;
static void check(bool ok, const char* why) { ++checks; if (!ok) { std::cerr << why << '\n'; std::exit(1); } }
static Time at(int t) { return Time{} + std::chrono::seconds(t); }
static CpuProfile profile() { return {1,"cpu","package",100,true}; }
static Sample host() { return {Power::ac, 70, 8*GiB, 8*GiB, 20*GiB, 90}; }
static StopEvidence evidence() { return {true,false,true,true,false,true}; }
static void sensor(SupervisorCore& s, int t, double temp) {
    auto q = s.sensor().issue(at(t)); check(q.has_value(),"sensor request");
    check(s.sensor().accept(at(t),{*q,"cpu","package",temp},true),"sensor receipt");
}
static void ready(SupervisorCore& s) {
    for (int t=0;t<=30;++t) {
        check(s.heartbeat(at(t),t+1,true),"authenticated heartbeat"); sensor(s,t,70);
        auto r=s.tick(at(t),host(),evidence());
        check(r.policy.normal_work==(t==30),"preflight timing");
    }
    check(s.begin_live(at(30)) && s.allowed_classes(at(30))==3,"live permission");
}
int main() {
    {
        SensorGate g(profile()); auto q=g.issue(at(0)); check(q.has_value(),"request");
        check(!g.accept(at(0),{*q,"cpu","package",70},false),"untrusted reply");
        check(!g.accept(at(0),{*q,"cpu","wrong",70},true),"wrong sensor");
        check(!g.issue(at(1)),"one outstanding request until timeout");
        check(!g.accept(at(2),{*q,"cpu","package",70},true),"expired response");
        auto r=g.issue(at(2)); check(r.has_value(),"new request");
        check(!g.accept(at(2),{*q,"cpu","package",70},true),"old request");
        check(g.accept(at(2),{*r,"cpu","package",70},true),"valid response");
        check(g.consume(at(2))==70 && !g.consume(at(2)),"one-use reading");
        check(!g.accept(at(2),{*r,"cpu","package",70},true),"replay");
    }
    {
        SupervisorCore s(profile());
        for(int t=0;t<40;++t){s.heartbeat(at(t),t+1,true); check(!s.tick(at(t),host(),evidence()).policy.normal_work,"raw host temperature rejected");}
        check(!s.begin_live(at(39)),"no sensor no launch");
    }
    {
        SupervisorCore s(profile()); ready(s); auto h=host(); h.power=Power::battery;
        s.heartbeat(at(31),32,true); sensor(s,31,70);
        auto r=s.tick(at(31),h,evidence());
        check(r.stop.action==StopAction::checkpoint && s.allowed_classes(at(31))==0,"unplug revokes before checkpoint");
        s.heartbeat(at(32),33,true); sensor(s,32,95);
        r=s.tick(at(32),h,evidence());
        check(r.stop.action==StopAction::close,"later critical heat skips checkpoint");
        check(!s.begin_live(at(32)),"no restart");
    }
    {
        SupervisorCore s(profile()); ready(s); auto h=host(); h.power=Power::battery; h.charge=30;
        s.heartbeat(at(31),32,true); sensor(s,31,70);
        check(s.tick(at(31),h,evidence()).stop.action==StopAction::close,"low charge no checkpoint");
    }
    {
        SupervisorCore s(profile()); ready(s);
        check(s.allowed_classes(at(32))==0,"stalled tick expires work");
        sensor(s,31,70); s.tick(at(31),host(),evidence());
        sensor(s,32,70); s.tick(at(32),host(),evidence());
        sensor(s,33,70); check(s.tick(at(33),host(),evidence()).stop.work_revoked,"peer timeout stops");
    }
    {
        SupervisorCore s(profile()); ready(s); auto e=evidence(); e.owned_process=false;
        s.heartbeat(at(31),32,true); sensor(s,31,70);
        check(s.tick(at(31),host(),e).stop.phase==StopPhase::manual_stop,"lost ownership denies work without terminating");
        check(s.allowed_classes(at(31))==0,"ownership loss revokes work");
    }
    {
        SensorGate g(profile()); auto q=g.issue(at(0));
        check(q && g.accept(at(0),{*q,"cpu","package",std::nan("")},true),"invalid value receipt");
        check(!g.consume(at(0)),"NaN remains unknown");
        auto p=profile(); p.approved=false; SensorGate unapproved(p);
        check(!unapproved.issue(at(0)),"unapproved sensor cannot issue requests");
    }
    {
        SupervisorCore s(profile()); auto h=host(); h.charge=10;
        for(int t=0;t<=30;++t){s.heartbeat(at(t),t+1,true); sensor(s,t,70); check(!s.tick(at(t),h,evidence()).policy.normal_work,"critical charge blocks startup");}
        check(!s.begin_live(at(30)),"cannot launch with critical charge");
    }
    std::cout << checks << " integration assertions passed\n";
}
