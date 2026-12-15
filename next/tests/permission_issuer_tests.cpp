#include "permission_issuer.hpp"
#include "monitor_loop.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks=0;
static void check(bool b,const char* msg){++checks;if(!b){std::cerr<<msg<<'\n';std::exit(1);}}
static Time at(int ms){return Time{}+std::chrono::milliseconds(ms);}
int main(){
    Binding b{1,2,3}; PermissionIssuer issuer(b); PermissionCache cache(b);
    auto q=cache.issue(at(0));check(q.has_value(),"challenge");
    check(!issuer.reply(at(0),*q,true,3),"no observation");
    check(issuer.update(at(0),Power::ac,3),"healthy update");
    check(!issuer.reply(at(0),*q,false,3),"unauthenticated request");
    auto bad=*q;bad.binding.receiver=4;
    check(!issuer.reply(at(0),bad,true,3),"wrong receiver");
    auto p=issuer.reply(at(0),*q,true,3);check(p&&p->classes==3,"healthy reply");
    check(cache.accept(at(0),*p,true)&&cache.permits(at(0),Work::optional),"grant accepted");
    check(!issuer.reply(at(0),*q,true,3),"challenge replay");
    auto before=issuer.restriction();
    check(issuer.update(at(1000),Power::battery,3),"battery observation");
    auto r=issuer.restriction();check(r.power_revision>before.power_revision&&r.safety_revision>before.safety_revision,"new generations");
    check(cache.restrict(r.binding,r.power_revision,r.safety_revision,true)&&!cache.permits(at(1000),Work::normal),"revoked");
    q=cache.issue(at(1000));check(q.has_value(),"renewal");
    p=issuer.reply(at(1000),*q,true,3);check(p&&p->classes==0,"battery denies all");
    check(cache.accept(at(1000),*p,true)&&!cache.permits(at(1000),Work::normal),"deny accepted");
    q=cache.issue(at(2000));check(q.has_value(),"next renewal");
    check(!issuer.reply(at(2000),*q,true,3),"stale producer");
    check(issuer.update(at(2000),Power::ac,3),"new AC observation");
    p=issuer.reply(at(2000),*q,true,0);check(p&&p->classes==0,"invocation freshness mask");
    check(cache.accept(at(2000),*p,true),"mask accepted");
    check(!issuer.update(at(1999),Power::ac,3),"issuer rollback");
    check(!issuer.update(at(3000),Power::ac,3),"issuer permanently fenced");
    {
        PermissionCache c(b);auto request=c.issue(at(0));check(request.has_value(),"request");
        check(c.accept(at(100),Permit{*request,1,1,1,3},true),"grant");
        check(c.permits(at(200),Work::normal),"normal");
        check(!c.permits(at(199),Work::normal),"receiver rollback");
        check(!c.permits(at(300),Work::normal)&&!c.issue(at(1000)),"receiver permanently fenced");
    }
    {
        PermissionIssuer i(b);check(i.update(at(0),Power::ac,3),"update");
        check(!i.update(at(1),Power::ac,3,true),"terminal stop");
        check(!i.reply(at(2),Challenge{b,1},true,3),"terminal denies");
    }
    {
        MonitorLoop m(CpuProfile{1,"cpu","package",100,true});
        auto e=StopEvidence{true,false,true,true,false,true};
        Sample s{Power::ac,70,8*GiB,8*GiB,20*GiB,90};
        for(int n=0;n<=30;++n){auto t=at(n*1000);check(m.heartbeat(t,n+1,true),"heartbeat");auto sensor=m.sensor().issue(t);check(sensor.has_value(),"sensor query");check(m.sensor().accept(t,{*sensor,"cpu","package",70},true),"sensor response");auto v=m.poll(t,HostObservation{static_cast<unsigned>(n+1),t-900ms,t,s},e,false,[]{return true;},[](auto){return false;});check(v&&v->host_fresh,"fresh observation");}
        check(m.begin_live(at(30000)),"live");
        check(m.allowed_classes(at(31099))==3,"before acquisition expiry");
        check(m.allowed_classes(at(31100))==0,"at acquisition expiry before next tick");
    }
    std::cout<<checks<<" permission issuer and freshness assertions passed\n";
}
