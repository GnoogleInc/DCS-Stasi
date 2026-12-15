#include <algorithm>
#include <array>
#include <charconv>
#include <cstdint>
#include <iostream>
#include <limits>
#include <string_view>

// Read-only shadow worker. It has no DCS, filesystem, network or ledger API.
namespace {
using U = std::uint64_t;
constexpr U money_limit = 1'000'000'000'000ULL; // existing economy05 validation
constexpr U period = 600;
constexpr U max_u = std::numeric_limits<U>::max();
constexpr std::size_t line_limit = 256;
struct Line { std::array<char,line_limit> bytes{}; std::size_t size = 0; };
enum class Read { ok, end, bad };
Read read_line(std::istream& in, Line& line) {
    line.size = 0;
    for (;;) {
        const auto c = in.get();
        if (c == std::char_traits<char>::eof()) return line.size == 0 && in.eof() && !in.bad() ? Read::end : Read::bad;
        if (c == '\n') return line.size ? Read::ok : Read::bad;
        if (c < 32 || c > 126 || line.size == line.bytes.size()) return Read::bad;
        line.bytes[line.size++] = static_cast<char>(c);
    }
}
struct Fields { std::array<std::string_view,10> values{}; std::size_t size = 0; };
bool split(const Line& line, Fields& fields) {
    std::string_view s(line.bytes.data(),line.size);
    while (!s.empty()) {
        auto at = s.find(' ');
        auto part = s.substr(0,at);
        if (part.empty() || fields.size == fields.values.size()) return false;
        fields.values[fields.size++] = part;
        if (at == s.npos) return true;
        s.remove_prefix(at+1);
    }
    return false; // trailing space
}
bool number(std::string_view s, U& n) {
    if (s.empty() || (s.size()>1 && s.front()=='0')) return false;
    const auto r=std::from_chars(s.data(),s.data()+s.size(),n);
    return r.ec==std::errc{} && r.ptr==s.data()+s.size();
}
bool add(U a,U b,U& out) { if (b>max_u-a) return false; out=a+b; return true; }
bool mul(U a,U b,U& out) { if (a && b>max_u/a) return false; out=a*b; return true; }
bool calculate(const Fields& f, U& sequence) {
    const auto& v=f.values;
    U seq{},rev{};
    if (f.size<4 || v[0]!="STASI1" || !number(v[2],seq) || sequence==max_u || seq!=sequence+1 || !number(v[3],rev) || !rev) return false;
    U a{},b{},c{},d{},x{},y{};
    if (v[1]=="PING" && f.size==4) { x=1; y=0; }
    else if (v[1]=="INCOME" && f.size==8) {
        if (!number(v[4],a)||!number(v[5],b)||!number(v[6],c)||!number(v[7],d)||a>=money_limit||b>=period) return false;
        U total{}, credit{};
        if (!add(b,c,total)||!mul(total/period,d,credit)||!add(a,credit,x)||x>=money_limit) return false;
        y=total%period;
    } else if (v[1]=="POLICY" && f.size==8) {
        // Count only already-verified owned sites. Oil/factory sets disjoint.
        if (!number(v[4],a)||!number(v[5],b)||!number(v[6],c)||!number(v[7],d)||b>a||c>a-b) return false;
        U units{};
        if (!add(a,b,units)||!mul(units,d,x)) return false;
        y=c?10:0;
    } else if (v[1]=="PRICE" && f.size==6) {
        if (!number(v[4],a)||!number(v[5],b)||(b!=0&&b!=10)) return false;
        // Equivalent to floor(price * factor / 100), without overflow.
        const U factor=100-b;
        x=std::max<U>(1,(a/100)*factor+((a%100)*factor)/100);
        y=0;
    } else return false;
    sequence=seq;
    std::cout<<"STASI1 OK "<<v[1]<<' '<<seq<<' '<<rev<<' '<<x<<' '<<y<<'\n'<<std::flush;
    return static_cast<bool>(std::cout);
}
}
int main(int argc,char** argv) {
    if (argc!=2 || std::string_view(argv[1])!="--shadow-stdio") {
        std::cerr<<"Usage: StasiWorker --shadow-stdio (read-only; no live dispatch)\n"; return 2;
    }
    U sequence=0;
    for (;;) {
        Line line; auto status=read_line(std::cin,line);
        if (status==Read::end) return 0;
        Fields f;
        if (status!=Read::ok || !split(line,f) || !calculate(f,sequence)) {
            std::cerr<<"Rejected shadow frame; link closed\n"; return 3;
        }
    }
}
