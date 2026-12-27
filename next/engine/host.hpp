// Host services. The caller owns buffers, file handles and the campaign lock.
#pragma once
#include <cstring>
#include <limits>
#ifdef _WIN32
#define NOMINMAX
#include <winsock2.h>
#include <windows.h>
#include <tlhelp32.h>
#else
#include <unistd.h>
#include <cerrno>
#endif

namespace host {
constexpr int parts=1497, piece=700;
struct Assembly {
    std::uint16_t length[parts]; // zero means absent, otherwise byte count plus one
    char bytes[parts][piece];
};

static bool transfer(std::intptr_t fd, char* bytes, int size, bool writing) noexcept {
    while (size>0) {
#ifdef _WIN32
        DWORD count=0;
        HANDLE file=reinterpret_cast<HANDLE>(fd);
        if (!(writing ? WriteFile(file,bytes,size,&count,nullptr)
                      : ReadFile(file,bytes,size,&count,nullptr))) return false;
#else
        auto count=writing ? write(fd,bytes,size) : read(fd,bytes,size);
        if (count<0 && errno==EINTR) continue;
#endif
        if (count<=0) return false;
        size-=static_cast<int>(count);
        bytes+=count;
    }
    return true;
}
}

// Only operate on a new, exclusively created temporary file. The host publishes
// it after this function succeeds and the handle has closed.
API int write_verified(std::intptr_t fd,const char* data,int n) noexcept {
    if (n<0 || !data) return 0;
    if (!host::transfer(fd,const_cast<char*>(data),n,true)) return 0;
#ifdef _WIN32
    HANDLE file=reinterpret_cast<HANDLE>(fd);
    LARGE_INTEGER zero{},size{};
    if (!FlushFileBuffers(file) || !GetFileSizeEx(file,&size) || size.QuadPart!=n ||
        !SetFilePointerEx(file,zero,nullptr,FILE_BEGIN)) return 0;
#else
    if (fsync(fd)!=0 || lseek(fd,0,SEEK_END)!=n || lseek(fd,0,SEEK_SET)!=0) return 0;
#endif
    char block[32768];
    while (n>0) {
        int len=std::min(n,static_cast<int>(sizeof(block)));
        if (!host::transfer(fd,block,len,false) || std::memcmp(block,data,len)) return 0;
        data+=len;
        n-=len;
    }
    return 1;
}

API int assembly_size() noexcept { return sizeof(host::Assembly); }
API int put_piece(host::Assembly* a,int index,const char* raw,int length) noexcept {
    if (!a || index<1 || index>host::parts || length<0 || length>host::piece || !raw) return 0;
    std::memcpy(a->bytes[index-1],raw,length);
    a->length[index-1]=static_cast<std::uint16_t>(length+1);
    return 1;
}
API int finish_save(const host::Assembly* a,int count,std::uint32_t checksum,char* out,int capacity) noexcept {
    if (!a || !out || count<1 || count>host::parts || capacity<count*host::piece) return -1;
    int size=0,fields=0;
    std::uint32_t lo=1,hi=0;
    for (int i=0;i<host::parts;++i) {
        int n=a->length[i]-1;
        if (i>=count) {
            if (n>=0) return -1;
            continue;
        }
        if (n<0 || n>host::piece) return -1;
        for (int j=0;j<n;++j) {
            unsigned char c=a->bytes[i][j];
            if (c>127) return -1;
            lo+=c; hi+=lo;
            fields+=c==';';
        }
        lo%=65521; hi%=65521;
        std::memcpy(out+size,a->bytes[i],n);
        size+=n;
    }
    if (((hi<<16)|lo)!=checksum) return -1;
    return fields==8 || fields==9 ? size : -2;
}

// Scan complete log lines once. Avoid a Python lock and allocation for every
// unrelated simulator message. The session and sequence checks stay with commit.
API int save_lines(const char* data,int size,const char* prefix,int* pairs,int cap) noexcept {
    View raw(data,size),marker(prefix);
    int count=0;
    for (size_t start=0;start<raw.size();) {
        auto end=raw.find('\n',start);
        if (end==View::npos) break;
        View line=raw.substr(start,end-start);
        auto pos=line.find(marker);
        if (pos!=View::npos && (!pos || line.substr(0,pos).find("SCRIPTING")!=View::npos)) {
            auto body=line.substr(pos+marker.size());
            if (body.starts_with("save ") || body.starts_with("resume ") ||
                body.starts_with("startup report ") || body.starts_with("restored ") ||
                body.starts_with("player weapon ledger ")) {
                if (count>=cap) return -1;
                *pairs++=static_cast<int>(start+pos);
                *pairs++=static_cast<int>(end);
                ++count;
            }
        }
        start=end+1;
    }
    return count;
}

// A missing process snapshot is unknown, never a signal to stop the host.
API int host_status(int state,int child,double now,double* clock) noexcept {
    if (state==2) clock[0]=1;
    if (clock[0]==0 || child || state!=0) clock[1]=-1;
    else if (clock[1]<0) clock[1]=now;
    else if (now-clock[1]>=30) return 3;
    return state;
}

#ifdef _WIN32
API int dcs_processes(std::uint32_t* out,int capacity) noexcept {
    HANDLE snapshot=CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS,0);
    if (snapshot==INVALID_HANDLE_VALUE) return -1;
    PROCESSENTRY32W row{};
    row.dwSize=sizeof(row);
    int found=0;
    const wchar_t* names[]={L"dcs.exe",L"dcs_server.exe",L"dcs_updater.exe"};
    BOOL valid=Process32FirstW(snapshot,&row);
    if (!valid) found=-1;
    while (valid) {
        for (int i=0;i<3;++i) {
            if (_wcsicmp(row.szExeFile,names[i])!=0) continue;
            if (found>=capacity) { CloseHandle(snapshot); return -1; }
            *out++=i;
            *out++=row.th32ProcessID;
            ++found;
        }
        valid=Process32NextW(snapshot,&row);
        if (!valid && GetLastError()!=ERROR_NO_MORE_FILES) found=-1;
    }
    CloseHandle(snapshot);
    return found;
}

API DWORD launch_dcs(const wchar_t* exe,wchar_t* command,const wchar_t* directory,
                     HANDLE* handle,DWORD* pid) noexcept {
    STARTUPINFOW info{};
    info.cb=sizeof(info);
    PROCESS_INFORMATION proc{};
    if (!CreateProcessW(exe,command,nullptr,nullptr,FALSE,0,nullptr,directory,&info,&proc))
        return GetLastError();
    CloseHandle(proc.hThread);
    *handle=proc.hProcess;
    *pid=proc.dwProcessId;
    return 0;
}
API int dcs_alive(HANDLE child) noexcept {
    auto status=WaitForSingleObject(child,0);
    return status==WAIT_TIMEOUT ? 1 : status==WAIT_OBJECT_0 ? 0 : -1;
}
API void release_dcs(HANDLE child) noexcept { CloseHandle(child); }
#endif

// Size and contents come from the same open handle. A changed length or
// short read fails rather than accepting a prefix from a changing file.
static std::int64_t checkpoint_length(std::intptr_t fd) noexcept {
#ifdef _WIN32
    LARGE_INTEGER size{};
    if (!GetFileSizeEx(reinterpret_cast<HANDLE>(fd),&size)) return -1;
    return size.QuadPart;
#else
    auto size=lseek(fd,0,SEEK_END);
    if (lseek(fd,0,SEEK_SET)!=0) return -1;
    return size;
#endif
}
API int read_checkpoint(std::intptr_t fd,char* data,int length) noexcept {
    if (length<0 || !data || checkpoint_length(fd)!=length) return 0;
    return host::transfer(fd,data,length,false) && checkpoint_length(fd)==length;
}
