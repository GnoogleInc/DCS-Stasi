// Decode bounded Commander wire records. All offsets refer to the caller's bytes.
#pragma once
namespace commander {
static bool integer(View text,int& result,int digits,int limit,bool sign=false) noexcept {
    if (text.empty()) return false;
    bool negative=sign && text.front()=='-';
    if (negative) text.remove_prefix(1);
    if (text.empty() || text.size()>static_cast<size_t>(digits)) return false;
    result=0;
    for (char c:text) {
        if (c<'0' || c>'9') return false;
        result=result*10+(c-'0');
        if (result>limit) return false;
    }
    if (negative) result=-result;
    return true;
}
static bool split(View& text,View sep,View& value) noexcept {
    auto p=text.find(sep);
    if (p==View::npos) return false;
    value=text.substr(0,p);
    text.remove_prefix(p+sep.size());
    return true;
}
static bool aircraft_name(View name) noexcept {
    for (char c:name) {
        if ((c>='a' && c<='z') || (c>='A' && c<='Z') || (c>='0' && c<='9') ||
            c=='_' || c==' ' || c=='/' || c=='.' || c=='-') continue;
        return false;
    }
    return true;
}

// Return one (name offset, length, available aircraft) record per model.
// Keep zero-count models so the caller can check the entire fleet against the catalogue.
API int checkpoint_fleet(const char* data,int size,int* out,int capacity) noexcept {
    if (!data || !out || size<3 || size>250*83-1 || capacity<1) return -1;
    View raw(data,size);
    int count=0;
    for (int row=0;row<250;++row) {
        const auto end=raw.find('|');
        const View item=raw.substr(0,end);
        if (item.size()<3 || item.size()>82 || item[1]!=':' ||
            View("aohlr").find(item[0])==View::npos) return -1;
        const View name=item.substr(2);
        if (!aircraft_name(name)) return -1;
        int i=0;
        while (i<count && name!=View(data+out[3*i],out[3*i+1])) ++i;
        if (i==count) {
            if (count==capacity) return -1;
            out[3*i]=static_cast<int>(name.data()-data);
            out[3*i+1]=static_cast<int>(name.size());
            out[3*i+2]=0;
            ++count;
        }
        if (item[0]=='a') ++out[3*i+2];
        if (end==View::npos) return count;
        raw.remove_prefix(end+1);
    }
    return -1;
}

static bool stock(View text,const char* data,int* out,int cap,int& count,int& total) noexcept {
    count=0; total=0;
    for (;;) {
        auto comma=text.find(',');
        View pair=text.substr(0,comma),name;
        if (count>=cap || !split(pair,":",name) || name.empty()) return false;
        if (!aircraft_name(name)) return false;
        for (int i=0;i<count;++i)
            if (name==View(data+out[3*i],out[3*i+1])) return false;
        int amount;
        if (!integer(pair,amount,4300,10000)) return false;
        out[count*3]=static_cast<int>(name.data()-data);
        out[count*3+1]=static_cast<int>(name.size());
        out[count*3+2]=amount;
        ++count;
        total+=amount;
        if (comma==View::npos) return true;
        text.remove_prefix(comma+1);
    }
}
}

// Find the newest complete current-release heartbeat. Unusual records that
// exceed the normal output buffer are passed back to the reference reader.
API int theatre_heartbeat(const char* data,int size,const char* prefix,int* out,int cap,const char* station) noexcept {
    using namespace commander;
    View raw(data,size),marker(prefix);
    auto end=raw.rfind('\n');
    while (end!=View::npos && end>0) {
        auto before=raw.rfind('\n',end-1);
        auto start=before==View::npos ? 0 : before+1;
        View line=raw.substr(start,end-start);
        end=before;
        auto pos=line.find(marker);
        if (pos==View::npos) continue;
        line.remove_prefix(pos+marker.size());
        if (line.find(marker)!=View::npos) return -2;
        if (!line.starts_with("elapsed=")) continue;
        line.remove_prefix(8);
        View elapsed,event,items,field;
        if (!split(line," ",elapsed) || !split(line,station,event) ||
            (event!="heartbeat" && event!="status") || !split(line," | occupied=",items)) continue;
        const auto dot=elapsed.find('.');
        int seconds;
        if (!integer(elapsed.substr(0,dot),seconds,9,999999999)) return -2;
        if (dot!=View::npos) {
            View fraction=elapsed.substr(dot+1);
            if (fraction.empty() || fraction.size()>6 || fraction.find_first_not_of("0123456789")!=View::npos) return -2;
        }
        int count,total;
        if (!stock(items,data,out+9,cap,count,total)) return -2;
        while (!line.empty() && View(" \r\t\v\f").find(line.back())!=View::npos) line.remove_suffix(1);
        if (!split(line," | parked=",field) || !integer(field,out[4],4300,10000) ||
            !split(line," | held=",field) || !integer(field,out[5],4300,10000) ||
            !split(line," | lost=",field) || !integer(field,out[6],4300,10000) ||
            !integer(line,out[7],4300,10000) || out[5]>total) continue;
        out[0]=static_cast<int>(start);
        out[1]=static_cast<int>(elapsed.data()-data);
        out[2]=static_cast<int>(elapsed.size());
        out[3]=event=="heartbeat";
        out[8]=total;
        return count;
    }
    return -1;
}

API int journeys(const char* data,int size,int* out) noexcept {
    using namespace commander;
    constexpr View phase[]={"pending","moving","missing","landing","deployed"};
    View raw(data,size);
    int count=0;
    for (;;) {
        auto end=raw.find('|');
        View job=raw.substr(0,end),part;
        if (count==4 || !split(job,":",part) || !integer(part,out[0],6,999999)) return 0;
        if (!split(job,":",part) || (part!="air" && part!="ground")) return 0;
        out[1]=part=="ground";
        if (!split(job,":",part)) return 0;
        int i=0;
        while (i<5 && phase[i]!=part) ++i;
        if (i==5) return 0;
        out[2]=i;
        if (!split(job,":",part) || !integer(part,out[3],7,1000000,true) ||
            !integer(job,out[4],7,1000000,true)) return 0;
        out+=5;
        ++count;
        if (end==View::npos) return count;
        raw.remove_prefix(end+1);
    }
}

API int terrain_row(const char* data,int size,Byte* out) noexcept {
    if (size!=224) return 0;
    for (int i=0;i<size;++i) {
        char c=data[i];
        if (c>='0' && c<='9') out[i]=c-'0';
        else if (c>='A' && c<='Z') out[i]=10+c-'A';
        else if (c>='a' && c<='z') out[i]=36+c-'a';
        else if (c=='-' || c=='_') out[i]=62+(c=='_');
        else return 0;
    }
    return 1;
}

// Strictly bounded arrays for live zone corners and the ordered hull. Only
// decode the mission report; purchase authority stays in the command handler.
API int zone_points(const char* data,int size,int width,int* out,int capacity) noexcept {
    if (width!=2 && width!=3) return -1;
    View raw(data,size);
    if (raw=="none") return 0;
    int count=0;
    for (;;) {
        if (count>=capacity) return -1;
        auto comma=raw.find(',');
        View row=raw.substr(0,comma);
        for (int i=0;i<width;++i) {
            View field=row;
            if (i+1<width && !commander::split(row,":",field)) return -1;
            if (!commander::integer(field,out[i],4300,1000000,true)) return -1;
        }
        if (width==3 && (out[0]<1 || out[0]>16)) return -1;
        out+=width;
        ++count;
        if (comma==View::npos) return count;
        raw.remove_prefix(comma+1);
    }
}

// Normal DCS layout records are signed decimal integers. Return -1 for
// non-standard encodings so the host can apply its full legacy parser.
API int airfield_layout(const char* data,int size,double cx,double cz,int* out,int capacity) noexcept {
    View raw(data,size);
    int count=0;
    for (;;) {
        auto end=raw.find('|');
        View row=raw.substr(0,end),kind;
        if (!commander::split(row,":",kind)) return -1;
        int n=kind=="r"?5:kind=="p"?2:0;
        if (!n) return -1;
        int v[5]{};
        for (int i=0;i<n;++i) {
            View field=row;
            if (i+1<n && !commander::split(row,":",field)) return -1;
            if (!commander::integer(field,v[i],8,99999999,true)) return -1;
        }
        double dx=v[0]-cx,dz=v[1]-cz;
        bool valid=n==2 || (std::abs(v[2])<=10000 && v[3]>0 && v[3]<=10000 && v[4]>0 && v[4]<=1000);
        if (valid && dx*dx+dz*dz<=15000.0*15000.0) {
            if (count>=capacity) return -2;
            std::copy_n(v,5,out);
            out+=5;
            ++count;
        }
        if (end==View::npos) return count;
        raw.remove_prefix(end+1);
    }
}

// Apply an ordered checkpoint capture ledger against this theatre's opening owners.
// 0 blue, 1 red, 2 neutral. Caller discards the output on any malformed entry.
API int capture_ledger(const char* data,int size,const int* ids,const Byte* opening,
                       int count,Byte* result) noexcept {
    if (!data || !ids || !opening || !result || count<1 || size<1) return 0;
    std::memcpy(result,opening,count);
    View rest(data,size), previous;
    if (rest=="none") return 1;
    for (int n=0;n<count;++n) {
        const auto end=rest.find('|');
        View token=rest.substr(0,end);
        if (token<=previous) return 0;
        previous=token;
        char code='b';
        if (token.size()>2 && token[1]==':') {
            code=token[0];
            if (code=='b') return 0;
            token.remove_prefix(2);
        }
        int key;
        if (token.empty() || token.front()=='0' || !commander::integer(token,key,9,999999999)) return 0;
        const auto index=std::lower_bound(ids,ids+count,key)-ids;
        if (index==count || ids[index]!=key || opening[index]==0 || result[index]!=opening[index]) return 0;
        if (code=='b') result[index]=0;
        else if ((code=='r' || code=='d') && opening[index]==2) result[index]=1;
        else if (code=='n' && opening[index]==1) result[index]=2;
        else return 0;
        if (end==View::npos) return 1;
        rest.remove_prefix(end+1);
    }
    return 0;
}

// Retain the ABI 3 entry point used by existing Syria host tools.
API int heartbeat(const char* data,int size,const char* prefix,int* out,int cap) noexcept {
    return theatre_heartbeat(data,size,prefix,out,cap," Rayak | stock=");
}

// Match territoryCapture.wire's lexical sort (site identifiers vary in width).
API int restore_territory(const int* ids,const Byte* opening,const Byte* current,
                          const Byte* paid,int count,char* out,int capacity) noexcept {
    if (!ids || !opening || !current || !paid || !out || count<1 || count>256 || capacity<4) return -1;
    char storage[256][12];
    std::array<View,256> parts;
    int used=0;
    for (int i=0;i<count;++i) {
        if (ids[i]<1 || opening[i]>2 || current[i]>2) return -1;
        if (current[i]==opening[i]) continue;
        if (opening[i]==0) return -1;
        char* token=storage[used];
        char* digits=token;
        if (current[i]!=0) {
            *digits++=current[i]==2 ? 'n' : paid[i] ? 'r' : 'd';
            *digits++=':';
        }
        const auto result=std::to_chars(digits,token+12,ids[i]);
        if (result.ec!=std::errc{}) return -1;
        parts[used++]=View(token,result.ptr-token);
    }
    if (!used) {
        std::memcpy(out,"none",4);
        return 4;
    }
    std::sort(parts.begin(),parts.begin()+used);
    int size=0;
    for (int i=0;i<used;++i) {
        auto token=parts[i];
        if (capacity-size<static_cast<int>(token.size())+(i!=0)) return -1;
        if (i) out[size++]='|';
        std::memcpy(out+size,token.data(),token.size());
        size+=static_cast<int>(token.size());
    }
    return size;
}

// Loss entries carry a stable site ID and a one-based defender slot.
API int garrison_losses(const int* ids,const int* limits,int count,
                        const char* data,int size) noexcept {
    if (!ids || !limits || count<1 || !data || size<0) return 0;
    if (!size) return 1;
    View rest(data,size), previous;
    for (;;) {
        const auto end=rest.find('|');
        View token=rest.substr(0,end),site;
        if (token<=previous) return 0;
        previous=token;
        int id,slot;
        if (!commander::split(token,":",site) || site.empty() || token.empty() ||
            site.front()=='0' || token.front()=='0' ||
            !commander::integer(site,id,9,999999999) || !commander::integer(token,slot,3,256)) return 0;
        const auto i=std::lower_bound(ids,ids+count,id)-ids;
        if (i==count || ids[i]!=id || slot>limits[i]) return 0;
        if (end==View::npos) return 1;
        rest.remove_prefix(end+1);
    }
}
