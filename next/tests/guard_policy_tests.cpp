#include "guard_policy.hpp"
#include <cstdlib>
#include <iostream>
using namespace stasi::guard;
static int checks = 0;
static void check(bool condition, const char* message) {
    ++checks;
    if (!condition) { std::cerr << "FAIL: " << message << '\n'; std::exit(1); }
}
static Sample healthy() { return {Power::ac, 70.0, 8*GiB, 8*GiB, 20*GiB, 90}; }
static Time at(int sec) { return Time{} + std::chrono::seconds(sec); }
static void ready(Policy& p) {
    auto s = healthy();
    for (int i = 0; i < 30; ++i)
        check(!p.update(at(i), s).normal_work, "preflight cannot permit before 30 seconds");
    check(p.update(at(30), s).normal_work, "stable AC and sensors enable");
    check(p.begin_live(at(30)), "explicit live transition");
}
int main() {
    {
        Policy p; auto s = healthy(); s.cpu_c.reset();
        for(int i=0;i<=45;++i) check(!p.update(at(i),s).normal_work,"missing sensor blocks");
        check(!p.begin_live(at(45)),"cannot bypass preflight");
    }
    {
        Policy p; auto s=healthy(); s.power=Power::battery;
        for(int i=0;i<=45;++i) check(!p.update(at(i),s).normal_work,"battery blocks even at high charge");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.power=Power::battery;
        auto r=p.update(at(31),s);
        check(r.request_stop && !r.normal_work,"unplug latches stop");
        check(p.update(at(32),healthy()).request_stop,"replug cannot cancel stop");
        check(!p.begin_live(at(32)),"no automatic restart");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.power=Power::unknown;
        check(!p.update(at(31),s).normal_work,"unknown power denies immediately");
        p.update(at(32),s); p.update(at(33),s);
        check(p.update(at(34),s).request_stop,"unknown power timeout");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.cpu_c=95;
        check(p.update(at(31),s).request_stop,"critical temperature immediate");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.ram=GiB-1; s.cpu_c.reset();
        check(p.update(at(31),s).request_stop,"critical RAM despite missing CPU reading");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.cpu_c=86;
        for(int i=31;i<41;++i) check(p.update(at(i),s).state==State::normal,"temperature dwell");
        auto r=p.update(at(41),s);
        check(r.state==State::limited && !r.optional_work && r.normal_work,"thermal limit");
        for(int i=42;i<102;++i) p.update(at(i),healthy());
        check(p.update(at(102),healthy()).state==State::normal,"60s recovery");
    }
    {
        Policy p; ready(p); auto s=healthy(); s.cpu_c=91;
        for(int i=31;i<=36;++i) p.update(at(i),s);
        check(!p.update(at(37),s).normal_work,"protect blocks normal work");
        for(int i=38;i<46;++i) p.update(at(i),s);
        check(p.update(at(46),s).request_stop,"persistent protect stops");
    }
    {
        Policy p; ready(p);
        check(p.update(at(34),healthy()).request_stop,"sample gap fails closed");
    }
    {
        Policy p; auto s=healthy();
        for(int i=0;i<30;++i) p.update(at(i),s);
        s.power=Power::unknown; p.update(at(30),s);
        for(int i=31;i<61;++i) check(!p.update(at(i),healthy()).normal_work,"AC timer resets");
        check(p.update(at(61),healthy()).normal_work,"AC revalidated");
    }
    {
        Policy p;
        for(int i=0;i<=30;++i) p.update(at(i),healthy());
        check(!p.begin_live(at(32)),"stale preflight cannot launch");
    }
    {
        Policy p; auto s=healthy(); s.cpu_c.reset();
        for(int i=0;i<=29;++i) p.update(at(i),s);
        for(int i=0;i<100;++i)
            check(!p.update(at(30)+std::chrono::milliseconds(i),healthy()).normal_work,
                  "rapid polls cannot replace spaced preflight");
        for(int i=31;i<39;++i) p.update(at(i)+std::chrono::milliseconds(100),healthy());
        check(p.update(at(39)+std::chrono::milliseconds(100),healthy()).normal_work,
              "ten spaced valid readings enable");
    }
    std::cout << checks << " checks passed\n";
}
