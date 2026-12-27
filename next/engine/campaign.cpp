// Campaign calculations and local host services. No access to DCS memory.
#include <algorithm>
#include <array>
#include <charconv>
#include <cstdint>
#include <cmath>
#include <string_view>

#ifdef _WIN32
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

using View = std::string_view;
using Byte = std::uint8_t;
API int campaign_abi() noexcept { return 3; }

// Keep original tagged-line order for protocols with bounded lookback windows.
// A second tag on a line requires the full Python search semantics.
API int index_log(const char* data, int size, const char* prefix, int* out, int capacity) noexcept {
    View raw(data, size), tag(prefix);
    int count = 0;
    for (size_t start = 0; start < raw.size();) {
        auto end = start;
        while (end < raw.size() && raw[end]!='\r' && raw[end]!='\n') ++end;
        if (end == raw.size()) break;
        auto line = raw.substr(start, end-start);
        auto pos = line.find("[STASI-");
        if (pos != View::npos) {
            if (count >= capacity || line.find("[STASI-",pos+1) != View::npos) return -1;
            *out++ = static_cast<int>(start);
            *out++ = static_cast<int>(end);
            int topic = -1, length = 0;
            if (line.substr(pos).starts_with(tag)) {
                auto body = line.substr(pos+tag.size());
                auto stop = body.find(' ');
                auto key = body.substr(0,stop);
                if (stop!=View::npos && (key=="red" || key=="blue" || key=="airbase" || key=="garrison"))
                    stop = body.find(' ',stop+1);
                if (stop!=View::npos && stop<=32) {
                    topic = static_cast<int>(start+pos+tag.size());
                    length = static_cast<int>(stop);
                }
            }
            *out++ = topic;
            *out++ = length;
            ++count;
        }
        start = end+1;
    }
    return count;
}

API void relief_pixels(const Byte* grid, Byte* out) noexcept {
    constexpr int width = 224;
    for (int i=0; i<width*width; ++i) {
        int h = grid[i];
        if (h == 255) {
            std::fill_n(out,4,0);
        } else if (!h) {
            out[0]=14; out[1]=43; out[2]=62; out[3]=255;
        } else {
            int slope = i%width ? grid[i-1]-h : 0;
            if (i>=width && grid[i-width]!=255) slope += grid[i-width]-h;
            int shade = std::clamp(slope*2,-17,22);
            out[0]=39+h+shade; out[1]=61+h/2+shade; out[2]=57+h/2+shade; out[3]=255;
        }
        out += 4;
    }
}

// Sites are sorted by numeric ID so equal distances prefer the lower ID.
static double distance2(const double* a, const double* b) noexcept {
    double x=a[0]-b[0], z=a[1]-b[1];
    return x*x+z*z;
}
API void nearest(const double* sites, int n, const double* points, int count, int* indices) noexcept {
    for (int j=0; j<count; ++j) {
        double best=1e100;
        for (int i=0; i<n; ++i) {
            double d=distance2(sites+2*i,points+2*j);
            if (d<best) { best=d; indices[j]=i; }
        }
    }
}

// Only game reports and opening ownership are passed to the recon planner.
struct Report {
    double known, neutral, recent, observationAge, intelAge, threat, review, importance, hq, pending;
};
static_assert(sizeof(Report)==10*sizeof(double));
API void recon(const double* sites, int n, const Report* rows, double* scores) noexcept {
    constexpr double ttl=1800;
    for (int i=0; i<n; ++i) {
        const auto& r=rows[i];
        bool known=r.known!=0;
        if (!known && r.neutral) {
            for (int j=0; j<n; ++j) {
                if (rows[j].recent && distance2(sites+2*i,sites+2*j)<2500000000.0) {
                    known=true; break;
                }
            }
        }
        if (!known) { scores[i]=-1; continue; }
        double urgency=std::max(0.,1-r.observationAge/ttl)*40;
        double coverage=std::clamp(r.intelAge,0.,ttl)/ttl*30;
        scores[i]=urgency+coverage+r.threat+r.review+r.importance*.5+10*r.hq+45*r.pending;
    }
}

// Stable time ordering is significant for reports received at the same time.
struct Event { std::int64_t site, first, last; };
API int forecast(const Event* rows, int n, std::int64_t now, int* confidence) noexcept {
    if (n<1 || n>192) return -1;
    std::array<int,192> order{}, counts{};
    for (int i=0; i<n; ++i) order[i]=i;
    std::sort(order.begin(),order.begin()+n,[&](int i,int j){
        return rows[i].first==rows[j].first ? i<j : rows[i].first<rows[j].first;
    });
    auto event=[&](int i)->const Event& { return rows[order[i]]; };
    auto unique=[&](int i){
        return (!i || event(i-1).first!=event(i).first) &&
               (i+1==n || event(i+1).first!=event(i).first);
    };
    const auto& latest=event(n-1);
    if (now-latest.last>=900 || !unique(n-1)) return -1;
    int total=0, best=0, target=-1;
    for (int i=1; i<n; ++i) {
        auto& a=event(i-1); auto& b=event(i);
        if (a.site!=latest.site || b.site==latest.site || !unique(i-1) || !unique(i)
            || b.first-a.first>1800) continue;
        int j=0;
        while (event(j).site!=b.site) ++j;
        ++total;
        if (++counts[j]>best) { best=counts[j]; target=order[j]; }
    }
    if (best<2 || best*2<=total) return -1;
    *confidence=std::min(90,100*best/(total+1));
    return target;
}

// Decode all names before filtering hidden units. Python retains UTF-8 replacement,
// duplicate identity checks and visibility policy. A noncanonical row takes the
// original strict parser, so the fast path never returns a partial snapshot.
static int nibble(char c) noexcept {
    if (c>='0' && c<='9') return c-'0';
    if (c>='a' && c<='f') return c-'a'+10;
    return -1;
}
API int census(const char* data, int size, int* out, int capacity, Byte* names) noexcept {
    constexpr View categories[]={"ground","plane","helicopter","ship"};
    View raw(data,size);
    int n=0, offset=0;
    while (!raw.empty()) {
        if (n>=capacity) return -1;
        auto end=raw.find('|');
        auto row=raw.substr(0,end);
        int fields=0;
        for (;;) {
            auto sep=row.find(':');
            View field=row.substr(0,sep);
            if (field.empty() || fields>=11) return -1;
            int& value=out[fields];
            if (fields==1) {
                value=0;
                while (value<4 && categories[value]!=field) ++value;
                if (value==4) return -1;
            } else if (fields>=2 && fields<=4) {
                if (field.size()>320 || field.size()%2) return -1;
                for (size_t i=0; i<field.size(); i+=2) {
                    int a=nibble(field[i]), b=nibble(field[i+1]);
                    if (a<0 || b<0) return -1;
                    names[offset++]=static_cast<Byte>(16*a+b);
                }
                value=offset;
            } else {
                auto stop=field.data()+field.size();
                auto r=std::from_chars(field.data(),stop,value);
                if (r.ec!=std::errc{} || r.ptr!=stop) return -1;
            }
            ++fields;
            if (sep==View::npos) break;
            row.remove_prefix(sep+1);
        }
        if (fields==10) out[10]=0;
        else if (fields!=11) return -1;
        constexpr int low[]={0,0,0,0,0,-1000000,-1000000,1,0,0,0};
        constexpr int high[]={2,3,0,0,0,1000000,1000000,10000,2400,100000,100000};
        for (int i : {0,5,6,7,8,9,10})
            if (out[i]<low[i] || out[i]>high[i]) return -1;
        if (out[8] ? out[0]!=2 : (out[9] || out[10])) return -1;
        ++n;
        out+=11;
        if (end==View::npos) break;
        raw.remove_prefix(end+1);
        if (raw.empty()) return -1;
    }
    return n ? n : -1;
}

// Validate a whole route before publishing any points to the map.
API int route_points(const char* data, int size, int* out) noexcept {
    View raw(data,size);
    constexpr int low[]={-1000000,-1000000,-1000,0};
    constexpr int high[]={1000000,1000000,50000,1500};
    int count=0;
    while (!raw.empty()) {
        auto end=raw.find(',');
        auto point=raw.substr(0,end);
        if (++count>129 || point.empty() || point.size()>32) return -1;
        for (int i=0; i<4; ++i) {
            auto sep=point.find(':');
            if ((i==3)!=(sep==View::npos)) return -1;
            auto field=point.substr(0,sep);
            auto stop=field.data()+field.size();
            auto r=std::from_chars(field.data(),stop,*out);
            if (r.ec!=std::errc{} || r.ptr!=stop || *out<low[i] || *out>high[i]) return -1;
            ++out;
            if (i<3) point.remove_prefix(sep+1);
        }
        if (end==View::npos) break;
        raw.remove_prefix(end+1);
        if (raw.empty()) return -1;
    }
    return count;
}

// Integer campaign rules. Reject values outside the checked host domain
// before multiplying. The caller retains the exact Python path for those.
using Money = std::int64_t;
API int territory_yield(int sites, int oil, int factories, Money base, Money* out) noexcept {
    if (!out || sites<0 || sites>100000 || oil<0 || factories<0 || oil>sites ||
        factories>sites-oil || base<0 || base>1000000000000LL) return 0;
    constexpr int discount[] = {0,10,12,14,16,18,20};
    out[0] = (sites+oil)*base - std::max(0,sites-8)*(base*85/100);
    out[1] = discount[std::min(factories,6)];
    return 1;
}

API int campaign_income(Money earned, Money carry, Money elapsed, Money rate, Money* out) noexcept {
    constexpr Money limit=1000000000000LL;
    if (!out || earned<0 || earned>=limit || carry<0 || carry>=600 ||
        elapsed<0 || elapsed>1000000000 || rate<0 || rate>=limit) return 0;
    out[0]=earned+(carry+elapsed)/600*rate;
    out[1]=(carry+elapsed)%600;
    return 1;
}

// Entries use a single shared, numerically sorted site index. The two flags
// distinguish Red holdings and candidate sites. No live player data is used.
API void frontier(const double* xy, int n, const Byte* flags, const double* weights,
                  double* scores) noexcept {
    for (int i=0; i<n; ++i) {
        scores[i]=-1e30;
        if (!(flags[i]&2)) continue;
        double best=1e30;
        int support=0;
        for (int j=0; j<n; ++j) {
            if (!(flags[j]&1)) continue;
            const double x=xy[2*i]-xy[2*j], z=xy[2*i+1]-xy[2*j+1];
            const double d=x*x+z*z;
            best=std::min(best,d);
            if (d<=16000.0*16000.0) ++support;
        }
        if (best<=100000.0*100000.0)
            scores[i]=weights[i]+3*std::min(3,support)-std::sqrt(best)/5000;
    }
}

// One pass over airframes replaces a complete inventory scan at each base.
API int reserve_base(int n, const int* cells, const double* activity, const Byte* eligible,
                     int count, const int* aircraft) noexcept {
    constexpr int cap=512;
    if (n<=0 || n>cap || count<0 || count>1000000) return -1;
    std::array<int,cap> local{}, regional{}, matching{};
    for (int i=0; i<n; ++i) if (cells[i]<0 || cells[i]>=n) return -1;
    for (int j=0; j<count; ++j) {
        const int base=aircraft[2*j];
        if (base<0 || base>=n) return -1;
        ++local[base];
        ++regional[cells[base]];
        matching[cells[base]]+=aircraft[2*j+1]!=0;
    }
    int chosen=-1;
    double best=0;
    for (int i=0; i<n; ++i) if (eligible[i]) {
        const int cell=cells[i];
        const double score=local[i]*2+regional[cell]*.25+matching[cell]*.8
                          -std::min(2.0,activity[i]/40);
        if (chosen<0 || score<best) { chosen=i; best=score; }
    }
    return chosen;
}

// Operation records are (site index, age in seconds, result weight).
// Pending operations use -1 and keep the site reserved until resolved.
API int operation_history(int n, const int* rows, int count, Byte* ready, double* penalties) noexcept {
    if (n<=0 || n>512 || count<0 || count>512) return 0;
    std::array<int,512> age{}, failures{};
    age.fill(3600);
    std::fill_n(ready,n,1);
    std::fill_n(penalties,n,0.0);
    for (int j=0; j<count; ++j) {
        const int i=rows[3*j], elapsed=rows[3*j+1], weight=rows[3*j+2];
        if (i<0 || i>=n || elapsed<0) return 0;
        age[i]=std::min(age[i],elapsed);
        if (weight<0) ready[i]=0;
        else if (elapsed<7200) {
            if (weight==12) ++failures[i];
            penalties[i]+=weight*(1-elapsed/7200.0);
        }
    }
    for (int i=0; i<n; ++i)
        ready[i]=ready[i] && age[i]>=1800+std::min(2,failures[i])*900;
    return 1;
}
#include "host.hpp"
#include "commander.hpp"
#include "http.hpp"

// Checkpoint charges may use free cash only. Weapon refunds first extinguish
// unpaid costs. Rescue bonuses are new income and can pay outstanding repairs.
namespace settlement {
constexpr Money limit=1'000'000'000'000LL;
static bool valid(Money amount) noexcept { return amount>=0 && amount<limit; }
static Money payment(Money cash,Money reserved,Money income,Money due) noexcept {
    return std::min(due,std::max<Money>(0,cash+income-reserved));
}
}
API int weapon_account(Money cash,Money reserved,Money due,Money spent,Money refunded,
                       Money cost,Money refund,Money* result) noexcept {
    using namespace settlement;
    if (!result || !valid(cash) || !valid(reserved) || !valid(due) || !valid(spent) ||
        !valid(refunded) || !valid(cost) || !valid(refund)) return 0;
    due+=cost;
    const auto cancelled=std::min(due,refund);
    due-=cancelled;
    const auto credit=refund-cancelled;
    if (credit>spent-refunded) return -1;
    const auto paid=payment(cash,reserved,credit,due);
    result[0]=credit-paid;
    result[1]=due-paid;
    result[2]=spent+paid;
    result[3]=refunded+credit;
    return 1;
}

API int service_account(Money cash,Money reserved,Money outstanding,int blue,
                        const Money* before,const Money* after,Money* result) noexcept {
    using namespace settlement;
    if (!result || !before || !after || !valid(cash) || !valid(reserved) || !valid(outstanding)) return 0;
    // Blue bill, Red bill, rescued pilots, issued serial, expired pilots.
    for (int i=0;i<5;++i) {
        if (!valid(before[i]) || !valid(after[i])) return 0;
        if (after[i]<before[i]) return -1;
    }
    const auto bonus=blue ? (after[2]-before[2])*5000 : 0;
    const int side=blue ? 0 : 1;
    const auto due=outstanding+after[side]-before[side];
    const auto paid=payment(cash,reserved,bonus,due);
    result[0]=bonus-paid;
    result[1]=due-paid;
    return 1;
}
