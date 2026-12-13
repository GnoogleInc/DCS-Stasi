"""Read-only Windows DCS process watcher. Keeps a handle to obtain the real exit code."""
import csv, ctypes as c, json, subprocess, time
from ctypes import wintypes as w
from datetime import datetime, timezone

class Counters(c.Structure):
    _fields_=[('cb',w.DWORD),('PageFaultCount',w.DWORD)]+[(n,c.c_size_t) for n in ('PeakWorkingSetSize','WorkingSetSize','QuotaPeakPagedPoolUsage','QuotaPagedPoolUsage','QuotaPeakNonPagedPoolUsage','QuotaNonPagedPoolUsage','PagefileUsage','PeakPagefileUsage','PrivateUsage')]
class Performance(c.Structure):
    _fields_=[('cb',w.DWORD)]+[(n,c.c_size_t) for n in ('CommitTotal','CommitLimit','CommitPeak','PhysicalTotal','PhysicalAvailable','SystemCache','KernelTotal','KernelPaged','KernelNonpaged','PageSize')]+[(n,w.DWORD) for n in ('HandleCount','ProcessCount','ThreadCount')]

def dcs_processes():
    output=subprocess.check_output(['tasklist','/FO','CSV','/NH'],creationflags=0x08000000,text=True,errors='replace')
    return {int(row[1]):row[0] for row in csv.reader(output.splitlines()) if len(row)>1 and row[0].lower() in ('dcs.exe','dcs_server.exe') and row[1].isdigit()}

class ProcessTrace:
    def __init__(self,path):
        self.path=path;self.handles={};self.seen=set();self.k=c.WinDLL('kernel32',use_last_error=True);self.p=c.WinDLL('psapi',use_last_error=True)
        self.k.OpenProcess.argtypes=[w.DWORD,w.BOOL,w.DWORD];self.k.OpenProcess.restype=w.HANDLE
        self.k.CloseHandle.argtypes=[w.HANDLE];self.k.CloseHandle.restype=w.BOOL
        self.k.WaitForSingleObject.argtypes=[w.HANDLE,w.DWORD];self.k.WaitForSingleObject.restype=w.DWORD
        self.k.GetExitCodeProcess.argtypes=[w.HANDLE,c.POINTER(w.DWORD)];self.k.GetExitCodeProcess.restype=w.BOOL
        self.p.GetProcessMemoryInfo.argtypes=[w.HANDLE,c.POINTER(Counters),w.DWORD];self.p.GetProcessMemoryInfo.restype=w.BOOL
        self.p.GetPerformanceInfo.argtypes=[c.POINTER(Performance),w.DWORD];self.p.GetPerformanceInfo.restype=w.BOOL
    def emit(self,kind,**fields):
        with self.path.open('a',encoding='utf-8') as f:
            f.write(json.dumps({'utc':datetime.now(timezone.utc).isoformat(),'event':kind,**fields})+'\n');f.flush()
    def poll(self,processes):
        for pid,name in processes.items():
            if pid in self.handles:continue
            # Query + synchronize; never request terminate or write permissions.
            h=self.k.OpenProcess(0x00100000|0x1000|0x0400|0x0010,False,pid)
            if not h:h=self.k.OpenProcess(0x00100000|0x1000,False,pid)
            if h:
                self.handles[pid]=h;self.seen.add(pid);self.emit('attached',pid=pid,name=name)
            elif pid not in self.seen:
                self.seen.add(pid);self.emit('attach_failed',pid=pid,error=c.get_last_error())
        perf=Performance();perf.cb=c.sizeof(perf);system={}
        if self.p.GetPerformanceInfo(c.byref(perf),perf.cb):
            for key,field in [('commit_bytes','CommitTotal'),('commit_limit_bytes','CommitLimit'),('physical_available_bytes','PhysicalAvailable')]:system[key]=getattr(perf,field)*perf.PageSize
        for pid,h in list(self.handles.items()):
            status=self.k.WaitForSingleObject(h,0)
            if status==0:
                v=w.DWORD();ok=self.k.GetExitCodeProcess(h,c.byref(v))
                self.emit('exit',pid=pid,exit_code=v.value if ok else None,exit_hex=f'0x{v.value:08X}' if ok else None,**system)
                self.k.CloseHandle(h);del self.handles[pid];continue
            if status!=0x102:
                self.emit('wait_error',pid=pid,error=c.get_last_error());continue
            ctr=Counters();ctr.cb=c.sizeof(ctr);fields={}
            if self.p.GetProcessMemoryInfo(h,c.byref(ctr),ctr.cb):fields={'working_set_bytes':ctr.WorkingSetSize,'private_commit_bytes':ctr.PrivateUsage,'peak_working_set_bytes':ctr.PeakWorkingSetSize,'page_faults':ctr.PageFaultCount}
            self.emit('sample',pid=pid,**fields,**system)
    def close(self):
        for h in self.handles.values():self.k.CloseHandle(h)
        self.handles.clear()
