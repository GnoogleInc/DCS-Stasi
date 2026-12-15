#include "stop_coordinator.hpp"
#include "permission_cache.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks = 0;
static void check(bool b, const char* message) { ++checks; if (!b) { std::cerr << "FAIL: " << message << '\n'; std::exit(1); } }
static Time at(int n) { return Time{} + std::chrono::seconds(n); }
int main() {
    StopEvidence e{true,false,true,true,false,true};
    {
        StopCoordinator s;
        check(s.trigger(at(0),StopCause::unplug,e).action==StopAction::checkpoint,"one checkpoint");
        for(int i=1;i<10;++i) check(s.trigger(at(i),StopCause::unplug,e).action==StopAction::none,"repeat cannot extend checkpoint");
        check(s.tick(at(10),e).action==StopAction::close,"checkpoint deadline closes");
        check(s.tick(at(25),e).phase==StopPhase::manual_stop,"no implicit termination");
        check(s.tick(at(26),e).action==StopAction::none,"no repeated escalation");
        auto exited=e; exited.exited=true;
        check(s.tick(at(27),exited).phase==StopPhase::exited,"exit verified after manual hold");
    }
    {
        StopCoordinator s(true);
        check(s.trigger(at(0),StopCause::unplug,e).action==StopAction::checkpoint,"checkpoint begins");
        check(s.trigger(at(2),StopCause::critical,e).action==StopAction::close,"urgent bypasses save");
        check(s.deadline()==at(7),"urgent deadline");
        check(s.trigger(at(4),StopCause::critical,e).action==StopAction::none && s.deadline()==at(7),"urgent repeats do not extend");
        check(s.tick(at(7),e).action==StopAction::terminate,"explicitly opted in escalation");
        check(s.tick(at(8),e).action==StopAction::none,"terminate only once");
        check(s.tick(at(12),e).phase==StopPhase::manual_stop,"termination not assumed successful");
    }
    {
        StopCoordinator s(true); auto no=e; no.owned_process=false;
        check(s.trigger(at(0),StopCause::critical,no).phase==StopPhase::manual_stop,"no ownership no side effect");
        no.exited=true;
        check(s.tick(at(1),no).phase==StopPhase::manual_stop,"unproven exit ignored");
    }
    {
        StopCoordinator s; s.trigger(at(0),StopCause::owner_stop,e);
        auto ack=e; ack.checkpoint_verified=true;
        auto r=s.tick(at(2),ack);
        check(r.action==StopAction::close && r.save==SaveOutcome::new_verified,"verified checkpoint closes early");
    }
    {
        StopCoordinator s; s.trigger(at(10),StopCause::owner_stop,e);
        check(s.tick(at(9),e).action==StopAction::close,"clock rollback abandons checkpoint");
    }
    {
        Watchdog w;
        check(w.expired(at(0)),"no heartbeat means expired");
        check(w.observe(at(1),1) && !w.expired(at(3)),"fresh heartbeat");
        check(!w.observe(at(3),1) && w.expired(at(4)),"replay cannot refresh heartbeat");
        check(!w.observe(at(0),2),"clock rollback rejected");
        check(!w.observe(at(4),2),"expired watchdog cannot be revived");
    }
    Binding b{1,2,3};
    {
        PermissionCache c(b);
        auto p=c.issue(at(0)); check(p.has_value(),"challenge issued");
        Permit grant{*p,1,1,1,3};
        check(!c.accept(at(0),grant,false),"unauthenticated response rejected");
        check(c.accept(at(1),grant,true) && c.permits(at(1),Work::optional),"valid permit");
        check(!c.accept(at(2),grant,true),"replay denied");
        check(c.issue(at(2)).has_value(),"renewal issued");
        check(!c.permits(at(3),Work::normal),"pending renewal cannot extend deadline");
    }
    {
        PermissionCache c(b); auto p=c.issue(at(0)); auto q=c.issue(at(1));
        check(p && q && !c.issue(at(1)),"rate limited");
        check(c.accept(at(1),Permit{*q,2,1,1,1},true),"newer challenge accepted");
        check(!c.accept(at(2),Permit{*p,3,1,1,3},true),"older challenge fenced");
        check(c.restrict(b,2,2,true) && !c.permits(at(2),Work::normal),"immediate restriction");
        auto r=c.issue(at(2));
        check(r && !c.accept(at(2),Permit{*r,4,1,2,3},true),"old power revision denied");
        check(!c.accept(at(2),Permit{*r,4,2,2,2},true),"optional only denied");
        check(c.accept(at(2),Permit{*r,4,2,2,1},true),"fresh normal only");
        c.fence(); check(!c.permits(at(2),Work::normal) && !c.issue(at(3)),"guard replacement invalidates receiver");
    }
    {
        PermissionCache c(b); auto p=c.issue(at(0));
        check(!c.accept(at(3),Permit{*p,1,1,1,3},true),"late reply rejected");
        auto q=c.issue(at(3)); auto bad=*q; bad.binding.session=9;
        check(!c.accept(at(3),Permit{bad,1,1,1,3},true),"session mismatch");
    }
    std::cout << checks << " supervisor assertions passed\n";
}
