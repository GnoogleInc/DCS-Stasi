// Windows x64 desktop shell. The game and embedded UI share a local Python host.
#define UNICODE
#define _UNICODE
#define NOMINMAX
#include <windows.h>
#include <shlobj.h>
#include <stdio.h>
#include "WebView2.h"

static HWND window;
static HANDLE events, backend;
static ICoreWebView2Controller *controller;
static BOOL hosting;
static bool caucasus, switchTheatre;
static WCHAR url[80], profile[MAX_PATH];
static void error(LPCWSTR message){
    KillTimer(window,1);
    MessageBoxW(window,message,L"Stasi Commander",MB_ICONERROR);
    DestroyWindow(window);
}
static void resize(void){
    RECT rect;
    if(controller && !IsIconic(window)){
        GetClientRect(window,&rect);
        controller->put_Bounds(rect);
    }
}
// Both completion handlers live for the entire process.
template<class Interface, const IID& Id, class Result>
class Completion final : public Interface {
    using Callback = HRESULT (*)(HRESULT, Result*);
    Callback callback;
public:
    explicit Completion(Callback fn) : callback(fn) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        if (!IsEqualIID(id, IID_IUnknown) && !IsEqualIID(id, Id)) return E_NOINTERFACE;
        *out = static_cast<Interface*>(this);
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return 2; }
    ULONG STDMETHODCALLTYPE Release() override { return 1; }
    HRESULT STDMETHODCALLTYPE Invoke(HRESULT hr, Result* result) override {
        return callback(hr, result);
    }
};

static HRESULT viewdone(HRESULT hr,ICoreWebView2Controller *result){
    ICoreWebView2 *web=NULL;
    if(FAILED(hr)||!result||FAILED(result->get_CoreWebView2(&web))){
        error(L"Cannot open the embedded map. Check the Microsoft Edge WebView2 Runtime.");return S_OK;
    }
    controller=result;
    controller->AddRef();
    resize();
    controller->put_IsVisible(TRUE);
    hr=web->Navigate(url);
    web->Release();
    if(FAILED(hr))error(L"Could not open the Stasi dashboard.");
    return S_OK;
}
static Completion<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler,
    IID_ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, ICoreWebView2Controller>
    view(viewdone);
static HRESULT envHandlerdone(HRESULT hr,ICoreWebView2Environment *env){
    if(FAILED(hr)||!env||FAILED(env->CreateCoreWebView2Controller(window,&view)))
        error(L"Install the Microsoft Edge WebView2 Runtime and reopen Stasi.");
    return S_OK;
}
static Completion<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler,
    IID_ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, ICoreWebView2Environment>
    envHandler(envHandlerdone);

static void open_view(unsigned port){
    typedef HRESULT (WINAPI *CreateView)(PCWSTR,PCWSTR,ICoreWebView2EnvironmentOptions*,ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler*);
    WCHAR path[MAX_PATH];
    DWORD n=GetFullPathNameW(L"rebuild\\native\\WebView2Loader.dll",MAX_PATH,path,NULL);
    HMODULE dll=n && n<MAX_PATH?LoadLibraryExW(path,NULL,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32):NULL;
    CreateView create=dll?(CreateView)GetProcAddress(dll,"CreateCoreWebView2EnvironmentWithOptions"):NULL;
    swprintf(url,80,L"http://127.0.0.1:%u/",port);
    if(!create||FAILED(create(NULL,profile,NULL,&envHandler)))
        error(L"Cannot start WebView2. Keep the full Stasi folder together and install the WebView2 Runtime.");
}
static BOOL start_host(void){
    SECURITY_ATTRIBUTES sa={sizeof(sa),NULL,TRUE};
    STARTUPINFOW si={sizeof(si)};
    PROCESS_INFORMATION pi={0};
    HANDLE output;
    if(!CreatePipe(&events,&output,&sa,0))return FALSE;
    SetHandleInformation(events,HANDLE_FLAG_INHERIT,0);
    si.dwFlags=STARTF_USESTDHANDLES;
    si.hStdOutput=output;
    si.hStdError=CreateFileW(L"Commander-startup.log",GENERIC_WRITE,FILE_SHARE_READ,&sa,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,NULL);
    si.hStdInput=CreateFileW(L"NUL",GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE,&sa,OPEN_EXISTING,0,NULL);
    BOOL ok=FALSE;
    const WCHAR *runners[]={L"py.exe -3",L"python.exe"};
    for(int i=0;i<2&&!ok;i++){
        WCHAR cmd[192];
        swprintf(cmd,192,L"%ls -u rebuild\\desktop.py %lu",runners[i],GetCurrentProcessId());
        ok=CreateProcessW(NULL,cmd,NULL,NULL,TRUE,CREATE_NO_WINDOW,NULL,NULL,&si,&pi);
    }
    CloseHandle(output);CloseHandle(si.hStdError);CloseHandle(si.hStdInput);
    if(ok){backend=pi.hProcess;CloseHandle(pi.hThread);}
    return ok;
}
static void poll_host(void){
    static char line[40];static int used;
    DWORD available,n;
    while(PeekNamedPipe(events,NULL,0,NULL,&available,NULL)&&available){
        char ch;
        if(!ReadFile(events,&ch,1,&n,NULL)||!n)break;
        if(ch=='\n'){
            line[used]=0;used=0;
            if(line[0]=='P'&&!url[0]){
                unsigned port=(unsigned)atoi(line+1);
                if(port>0&&port<=65535)open_view(port);
            }else if(line[0]=='B')hosting=TRUE;
            else if(line[0]=='I')hosting=FALSE;
            else if((line[0]=='Q'||line[0]=='T')&&!hosting){
                switchTheatre=line[0]=='T';
                PostMessageW(window,WM_CLOSE,0,0);
                return;
            }
        }else if(used<39)line[used++]=ch;
    }
    if(WaitForSingleObject(backend,0)==WAIT_OBJECT_0)
        error(L"Stasi host exited. Check Commander-startup.log and Commander.log. Python 3.9 or newer and a full project checkout are required.");
}
static LRESULT CALLBACK events_proc(HWND w,UINT msg,WPARAM wp,LPARAM lp){
    switch(msg){
    case WM_TIMER:poll_host();return 0;
    case WM_SIZE:
        if(controller)controller->put_IsVisible(wp!=SIZE_MINIMIZED);
        resize();return 0;
    case WM_MOVE:if(controller)controller->NotifyParentWindowPositionChanged();break;
    case WM_SETFOCUS:if(controller)controller->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);break;
    case WM_CLOSE:
        poll_host();
        if(hosting){ShowWindow(w,SW_MINIMIZE);return 0;}
        break;
    case WM_DESTROY:
        KillTimer(w,1);
        if(controller){controller->Close();controller->Release();controller=NULL;}
        PostQuitMessage(0);return 0;
    }
    return DefWindowProcW(w,msg,wp,lp);
}
int WINAPI wWinMain(HINSTANCE instance,HINSTANCE previous,PWSTR command,int show){
    HWND existing=FindWindowW(L"StasiDesktopWindow",NULL);
    if(existing){ShowWindow(existing,SW_RESTORE);SetForegroundWindow(existing);return 0;}
    WCHAR folder[MAX_PATH];
    DWORD n=GetModuleFileNameW(NULL,folder,MAX_PATH);
    if(!n||n>=MAX_PATH||!wcsrchr(folder,L'\\'))return 1;
    *wcsrchr(folder,L'\\')=0;
    if(!SetCurrentDirectoryW(folder)||FAILED(SHGetFolderPathW(NULL,CSIDL_LOCAL_APPDATA,NULL,0,profile))||wcslen(profile)>MAX_PATH-40)return 1;
    wcscat(profile,L"\\StasiCommanderWebView");
    // Only known theatre names are used. A launcher choice overrides the last session.
    WCHAR selected[24]={};
    WCHAR settings[MAX_PATH];
    wcscpy(settings,profile);
    wcscat(settings,L"\\map.ini");
    DWORD supplied=GetEnvironmentVariableW(L"STASI_THEATRE",selected,24);
    if(!supplied || supplied>=24)
        GetPrivateProfileStringW(L"Campaign",L"Theatre",L"Syria",selected,24,settings);
    caucasus=wcscmp(selected,L"Caucasus")==0;
    const WCHAR* theatre=caucasus?L"Caucasus":L"Syria";
    if(!SetEnvironmentVariableW(L"STASI_THEATRE",theatre))return 1;
    CreateDirectoryW(profile,NULL);
    WritePrivateProfileStringW(L"Campaign",L"Theatre",theatre,settings);
    SetProcessDPIAware();
    if(FAILED(CoInitializeEx(NULL,COINIT_APARTMENTTHREADED)))return 1;
    WNDCLASSW wc={0};wc.lpfnWndProc=events_proc;wc.hInstance=instance;wc.lpszClassName=L"StasiDesktopWindow";
    wc.hbrBackground=(HBRUSH)GetStockObject(BLACK_BRUSH);wc.hCursor=LoadCursor(NULL,IDC_ARROW);
    if(!RegisterClassW(&wc))return 1;
    window=CreateWindowW(wc.lpszClassName,caucasus?L"Stasi Commander  /  Caucasus":L"Stasi Commander  /  Syria",WS_OVERLAPPEDWINDOW,CW_USEDEFAULT,CW_USEDEFAULT,1400,920,NULL,NULL,instance,NULL);
    if(!window)return 1;
    ShowWindow(window,SW_SHOWMAXIMIZED);
    if(!start_host())error(L"Install Python 3.9 or newer and keep Stasi.exe in the project folder.");
    else SetTimer(window,1,250,NULL);
    MSG m;
    while(GetMessage(&m,NULL,0,0)>0){TranslateMessage(&m);DispatchMessage(&m);}
    CoUninitialize();
    if(events)CloseHandle(events);
    if(backend)CloseHandle(backend);
    // Start with clean per-theatre catalogues after the old window has closed.
    if(switchTheatre){
        WCHAR app[MAX_PATH];
        DWORD len=GetModuleFileNameW(NULL,app,MAX_PATH);
        STARTUPINFOW si={sizeof(si)};
        PROCESS_INFORMATION child={};
        if(!len || len>=MAX_PATH ||
           !SetEnvironmentVariableW(L"STASI_THEATRE",caucasus?L"Syria":L"Caucasus") ||
           !CreateProcessW(app,NULL,NULL,NULL,FALSE,0,NULL,folder,&si,&child)){
            MessageBoxW(NULL,L"Could not restart Stasi on the selected map.",L"Stasi Commander",MB_ICONERROR);
            return 1;
        }
        CloseHandle(child.hThread);
        CloseHandle(child.hProcess);
    }
    return 0;
}

