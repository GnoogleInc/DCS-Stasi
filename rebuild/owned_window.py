"""Best-effort Win32 graceful close of the exact launcher-owned child only."""
import ctypes
from ctypes import wintypes
import os
import subprocess


def choose_and_close(child, windows, identity, post):
    # Never choose from an ambiguous set or an already exited child.
    if child.poll() is not None:
        return False
    candidates = [hwnd for hwnd in windows if identity(hwnd)==child.pid]
    if len(candidates)!=1:
        return False
    hwnd = candidates[0]
    if identity(hwnd)!=child.pid or child.poll() is not None:
        return False
    return post(hwnd) is True


def request_close(child):
    if os.name!='nt' or type(child) is not subprocess.Popen or child.poll() is not None:
        return False
    # Popen retains the process handle. Do not open a process by PID/name.
    user=ctypes.WinDLL('user32',use_last_error=True)
    callback=ctypes.WINFUNCTYPE(wintypes.BOOL,wintypes.HWND,wintypes.LPARAM)
    user.EnumWindows.argtypes=[callback,wintypes.LPARAM]
    user.EnumWindows.restype=wintypes.BOOL
    user.IsWindowVisible.argtypes=[wintypes.HWND]
    user.IsWindowVisible.restype=wintypes.BOOL
    user.GetWindow.argtypes=[wintypes.HWND,wintypes.UINT]
    user.GetWindow.restype=wintypes.HWND
    user.GetWindowThreadProcessId.argtypes=[wintypes.HWND,ctypes.POINTER(wintypes.DWORD)]
    user.GetWindowThreadProcessId.restype=wintypes.DWORD
    user.PostMessageW.argtypes=[wintypes.HWND,wintypes.UINT,wintypes.WPARAM,wintypes.LPARAM]
    user.PostMessageW.restype=wintypes.BOOL
    def identity(hwnd):
        pid=wintypes.DWORD()
        if (not user.IsWindowVisible(hwnd) or user.GetWindow(hwnd,4) or
                not user.GetWindowThreadProcessId(hwnd,ctypes.byref(pid))):
            return None
        return pid.value
    windows=[]
    @callback
    def collect(hwnd,_):
        if identity(hwnd)==child.pid:
            windows.append(hwnd)
        return len(windows)<2
    if not user.EnumWindows(collect,0):
        return False
    # WM_CLOSE is a request, not proof of exit; no forced termination.
    return choose_and_close(child,windows,identity,lambda hwnd:bool(user.PostMessageW(hwnd,0x0010,0,0)))
