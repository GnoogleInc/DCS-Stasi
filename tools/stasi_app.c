// Build from the repository root with tools/Build-Stasi.cmd.
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shellapi.h>
#include <wchar.h>

static HWND share, game, fog, openApp;
static HFONT font, title;
static HWND item(HWND w, LPCWSTR cls, LPCWSTR label, DWORD style, int x,int y,int width,int height,int id){
    HWND c=CreateWindowW(cls,label,WS_VISIBLE|WS_CHILD|style,x,y,width,height,w,(HMENU)(INT_PTR)id,NULL,NULL);
    SendMessage(c,WM_SETFONT,(WPARAM)font,TRUE);
    return c;
}
static BOOL checked(HWND c){return SendMessage(c,BM_GETCHECK,0,0)==BST_CHECKED;}
static LRESULT CALLBACK events(HWND w,UINT msg,WPARAM wp,LPARAM lp){
    switch(msg){
    case WM_CREATE:{
        font=CreateFontW(-17,0,0,0,400,0,0,0,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,L"Segoe UI");
        title=CreateFontW(-27,0,0,0,600,0,0,0,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,L"Segoe UI");
        HWND h=item(w,L"STATIC",L"Stasi   /   Syria",0,24,18,430,42,0);
        SendMessage(h,WM_SETFONT,(WPARAM)title,TRUE);
        item(w,L"STATIC",L"Dedicated server   \x2022   DCS.Stasi   \x2022   No rendering",0,26,64,470,30,0);
        game=item(w,L"BUTTON",L"Allow DCS players on my LAN",BS_AUTOCHECKBOX|WS_TABSTOP,26,108,460,30,1);
        share=item(w,L"BUTTON",L"Share Commander on my trusted LAN",BS_AUTOCHECKBOX|WS_TABSTOP,26,144,460,30,2);
        openApp=item(w,L"BUTTON",L"Open Commander on this laptop",BS_AUTOCHECKBOX|WS_TABSTOP,26,180,460,30,3);
        fog=item(w,L"BUTTON",L"Fog of war (hides the Red AI overlay)",BS_AUTOCHECKBOX|WS_TABSTOP,26,216,460,30,4);
        SendMessage(game,BM_SETCHECK,BST_CHECKED,0);
        SendMessage(openApp,BM_SETCHECK,BST_CHECKED,0);
        item(w,L"STATIC",L"Keep the host console open. It shows connection details and separate temporary passwords. Only the commander should have the website password.",0,26,264,460,82,0);
        item(w,L"BUTTON",L"Start dedicated server",BS_DEFPUSHBUTTON|WS_TABSTOP,26,358,265,42,5);
        item(w,L"BUTTON",L"Cancel",WS_TABSTOP,315,358,150,42,6);
        return 0;}
    case WM_COMMAND:
        if(LOWORD(wp)==1){
            EnableWindow(share,checked(game));
            if(!checked(game))SendMessage(share,BM_SETCHECK,BST_UNCHECKED,0);
        }
        if(LOWORD(wp)==6)DestroyWindow(w);
        if(LOWORD(wp)==5){
            WCHAR options[200]=L"--dedicated";
            if(!checked(game))wcscat(options,L" --local-only");
            else if(!checked(share))wcscat(options,L" --private-commander");
            if(checked(openApp))wcscat(options,L" --app-window");
            if(checked(fog))wcscat(options,L" --fog-of-war");
            if((INT_PTR)ShellExecuteW(w,L"open",L".\\Start Stasi.cmd",options,NULL,SW_SHOWNORMAL)<=32)
                MessageBoxW(w,L"Keep Stasi.exe beside Start Stasi.cmd in the full project folder.",L"Stasi",MB_ICONERROR);
            else DestroyWindow(w);
        }
        return 0;
    case WM_DESTROY: PostQuitMessage(0);return 0;
    }
    return DefWindowProc(w,msg,wp,lp);
}
int WINAPI wWinMain(HINSTANCE instance,HINSTANCE previous,PWSTR command,int show){
    WCHAR folder[MAX_PATH];
    DWORD length=GetModuleFileNameW(NULL,folder,MAX_PATH);
    if(!length||length>=MAX_PATH||!wcsrchr(folder,L'\\'))return 1;
    *wcsrchr(folder,L'\\')=0;
    if(!SetCurrentDirectoryW(folder))return 1;
    WNDCLASSW wc={0};wc.lpfnWndProc=events;wc.hInstance=instance;wc.lpszClassName=L"StasiHost";
    wc.hbrBackground=(HBRUSH)(COLOR_BTNFACE+1);wc.hCursor=LoadCursor(NULL,IDC_ARROW);
    if(!RegisterClassW(&wc))return 1;
    HWND w=CreateWindowW(wc.lpszClassName,L"Stasi Commander",WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX,CW_USEDEFAULT,CW_USEDEFAULT,530,470,NULL,NULL,instance,NULL);
    if(!w)return 1;
    ShowWindow(w,show);
    MSG m;
    while(GetMessage(&m,NULL,0,0)>0)if(!IsDialogMessage(w,&m)){TranslateMessage(&m);DispatchMessage(&m);}
    DeleteObject(font);DeleteObject(title);
    return 0;
}
