#include "supervisor_core.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks=0;
static void check(bool b,const char* msg){++checks;if(!b){std::cerr<<msg<<'\n';std::exit(1);}}
static Time at(int ms){return Time{}+std::chrono::milliseconds(ms);}
static CpuProfile profile(){return {7,"cpu","package",100,true,true};}
int main(){
    {
        SensorGate g(profile()); auto q=g.issue(at(1000));check(q.has_value(),"query");
        SensorReply r{*q,"cpu","package",70};
        check(!g.accept(at(1000),r,true),"legacy receipt denied in strict mode");
        check(!g.accept_acquired(at(1000),{r,1,at(1000),at(1000)},false),"untrusted");
        check(!g.accept_acquired(at(1000),{r,1,at(999),at(1000)},true),"cached acquisition");
        check(!g.accept_acquired(at(1000),{r,1,at(1000),at(1001)},true),"future completion");
        check(!g.accept_acquired(at(1000),{r,1,at(1000),at(999)},true),"inverted time");
        check(!g.accept_acquired(at(1000),{r,0,at(1000),at(1000)},true),"zero sequence");
        auto wrong=r;wrong.sensor_id="other";
        check(!g.accept_acquired(at(1000),{wrong,1,at(1000),at(1000)},true),"wrong identity");
        check(g.accept_acquired(at(1100),{r,1,at(1000),at(1050)},true),"fresh acquisition");
        check(g.consume(at(1100))==70&&!g.consume(at(1100)),"single use");
        q=g.issue(at(2000));check(q.has_value(),"renewal");r.request=*q;
        check(!g.accept_acquired(at(2000),{r,1,at(2000),at(2000)},true),"replayed provider sequence");
        check(g.accept_acquired(at(2000),{r,2,at(2000),at(2000)},true),"unchanged temperature is valid new sample");
        check(!g.consume(at(4000)),"expired reading");
        check(!g.issue(at(3999)),"rollback");
        check(!g.issue(at(5000))&&!g.configured(),"permanent sensor fence");
    }
    {
        SupervisorCore s(profile());Sample host{Power::ac,70,8*GiB,8*GiB,20*GiB,90};
        StopEvidence e{true,false,true,true,false,true};
        for(int i=0;i<=30;++i){auto t=at(i*1000);check(s.heartbeat(t,i+1,true),"heartbeat");auto q=s.sensor().issue(t);check(q.has_value(),"strict query");check(s.sensor().accept_acquired(t,{{*q,"cpu","package",70},static_cast<unsigned>(i+1),t,t},true),"strict acquisition");check(s.tick(t,host,e).policy.normal_work==(i==30),"preflight");}
        check(s.begin_live(at(30000)),"synthetic strict preflight");
        auto t=at(31000);check(s.heartbeat(t,32,true),"heartbeat");auto q=s.sensor().issue(t);check(q.has_value(),"query");
        check(!s.sensor().accept(t,{*q,"cpu","package",70},true),"legacy receipt cannot substitute");
        check(!s.tick(t,host,e).policy.normal_work&&s.allowed_classes(t)==0,"missing qualified reading revokes work");
    }
    std::cout<<checks<<" sensor acquisition assertions passed\n";
}
