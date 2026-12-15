"""Windows AC admission check; not a continuous hardware protection service."""
import ctypes
import os


class PowerStatus(ctypes.Structure):
    _fields_ = [('ac', ctypes.c_ubyte), ('flags', ctypes.c_ubyte),
                ('percent', ctypes.c_ubyte), ('system', ctypes.c_ubyte),
                ('lifetime', ctypes.c_uint32), ('full_lifetime', ctypes.c_uint32)]


def read_power():
    if os.name != 'nt':
        raise RuntimeError('Windows power status unavailable')
    status = PowerStatus()
    try:
        query = ctypes.WinDLL('kernel32', use_last_error=True).GetSystemPowerStatus
        query.argtypes = [ctypes.POINTER(PowerStatus)]
        query.restype = ctypes.c_int
        if not query(ctypes.byref(status)):
            raise OSError('GetSystemPowerStatus failed')
    except (AttributeError, OSError) as exc:
        raise RuntimeError('Cannot verify Windows AC power; Stasi startup refused.') from exc
    return status.ac, status.flags, status.percent


def require_ac(read=read_power):
    """Fail closed before profile changes and again before starting DCS."""
    ac, flags, percent = read()
    if any(type(n) is not int or not 0 <= n <= 255 for n in (ac, flags, percent)):
        raise RuntimeError('Invalid Windows power reading; Stasi startup refused.')
    if ac != 1:
        raise RuntimeError('Connect AC power and retry; Stasi startup requires confirmed AC.')
    if flags == 128:  # Windows explicitly reports no system battery (desktop).
        return
    if flags > 15 or percent > 100:
        raise RuntimeError('Battery status unknown; Stasi startup refused.')
    if flags & 4 or percent <= 10:
        raise RuntimeError('Critical battery condition; Stasi startup refused.')
