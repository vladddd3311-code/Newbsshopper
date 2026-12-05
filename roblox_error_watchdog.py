"""Close the owner of a Roblox log on new, explicit errors 256/279/1025.

No injection required. AutoRejoin remains responsible for launching accounts.
"""
import argparse
import ctypes
from ctypes import wintypes as W
import os
from pathlib import Path
import re
import time

ERROR = re.compile(r"\b(?:disconnect\s+code|error\s*code|errorCode)\s*[\"']?\s*[:=]\s*[\"']?\s*(256|279|1025)\b", re.I)


def error_code(line):
    match = ERROR.search(line)
    return int(match.group(1)) if match else None


class UniqueProcess(ctypes.Structure):
    _fields_ = [('pid', W.DWORD), ('started', W.FILETIME)]


class ProcessInfo(ctypes.Structure):
    _fields_ = [('process', UniqueProcess), ('app', W.WCHAR * 256),
                ('service', W.WCHAR * 64), ('kind', ctypes.c_int),
                ('status', W.ULONG), ('session', W.DWORD), ('restartable', W.BOOL)]


def filetime(value):
    return (value.dwHighDateTime << 32) | value.dwLowDateTime


class Windows:
    def __init__(self):
        self.kernel = ctypes.WinDLL('kernel32', use_last_error=True)
        self.rm = ctypes.WinDLL('rstrtmgr', use_last_error=True)
        self.kernel.OpenProcess.argtypes = [W.DWORD, W.BOOL, W.DWORD]
        self.kernel.OpenProcess.restype = W.HANDLE
        self.kernel.CloseHandle.argtypes = [W.HANDLE]
        self.kernel.QueryFullProcessImageNameW.argtypes = [W.HANDLE, W.DWORD, W.LPWSTR, ctypes.POINTER(W.DWORD)]
        self.kernel.GetProcessTimes.argtypes = [W.HANDLE] + [ctypes.POINTER(W.FILETIME)] * 4
        self.kernel.TerminateProcess.argtypes = [W.HANDLE, W.UINT]
        self.kernel.CreateMutexW.argtypes = [ctypes.c_void_p, W.BOOL, W.LPCWSTR]
        self.kernel.CreateMutexW.restype = W.HANDLE
        self.rm.RmStartSession.argtypes = [ctypes.POINTER(W.DWORD), W.DWORD, W.LPWSTR]
        self.rm.RmRegisterResources.argtypes = [W.DWORD, W.UINT, ctypes.POINTER(W.LPCWSTR), W.UINT, ctypes.c_void_p, W.UINT, ctypes.c_void_p]
        self.rm.RmGetList.argtypes = [W.DWORD, ctypes.POINTER(W.UINT), ctypes.POINTER(W.UINT), ctypes.POINTER(ProcessInfo), ctypes.POINTER(W.DWORD)]
        self.rm.RmEndSession.argtypes = [W.DWORD]

    def owners(self, path):
        session = W.DWORD()
        if self.rm.RmStartSession(ctypes.byref(session), 0, ctypes.create_unicode_buffer(33)):
            return []
        try:
            resources = (W.LPCWSTR * 1)(str(path))
            if self.rm.RmRegisterResources(session, 1, resources, 0, None, 0, None):
                return []
            needed, count, reason = W.UINT(), W.UINT(), W.DWORD()
            result = self.rm.RmGetList(session, ctypes.byref(needed), ctypes.byref(count), None, ctypes.byref(reason))
            if result != 234 or needed.value > 512:
                return []
            rows = (ProcessInfo * needed.value)()
            count.value = needed.value
            if self.rm.RmGetList(session, ctypes.byref(needed), ctypes.byref(count), rows, ctypes.byref(reason)):
                return []
            return [(r.process.pid, filetime(r.process.started)) for r in rows[:count.value]]
        finally:
            self.rm.RmEndSession(session)

    def close_owner(self, path, dry_run=False):
        closed = []
        for pid, expected_start in self.owners(path):
            handle = self.kernel.OpenProcess(0x1000 | (0 if dry_run else 1), False, pid)
            if not handle:
                continue
            try:
                name, size = ctypes.create_unicode_buffer(32768), W.DWORD(32768)
                times = [W.FILETIME() for _ in range(4)]
                if not self.kernel.QueryFullProcessImageNameW(handle, 0, name, ctypes.byref(size)):
                    continue
                if Path(name.value).name.lower() != 'robloxplayerbeta.exe':
                    continue
                if not self.kernel.GetProcessTimes(handle, *[ctypes.byref(t) for t in times]):
                    continue
                if filetime(times[0]) != expected_start:
                    continue  # Never act on a recycled PID.
                if dry_run or self.kernel.TerminateProcess(handle, 1):
                    closed.append(pid)
            finally:
                self.kernel.CloseHandle(handle)
        return closed


def run(dry_run=False):
    print("Automatic client termination disabled. Hopper Lua handles server recovery.", flush=True)
    return
    api = Windows()
    mutex = api.kernel.CreateMutexW(None, False, 'Local\\BssHopperErrorWatchdog')
    if not mutex or ctypes.get_last_error() == 183:
        return
    root = Path(os.environ['LOCALAPPDATA']) / 'Roblox' / 'logs'
    # Ignore every old line on startup, including old disconnects.
    offsets = {p: p.stat().st_size for p in root.glob('*Player*.log')}
    fragments, pending = {}, {}
    events = Path(__file__).with_name('watchdog_events.log')
    print('Roblox watchdog: 256/279/1025; dry-run=' + str(dry_run), flush=True)
    try:
        while True:
            paths = sorted(root.glob('*Player*.log'), key=lambda p: p.stat().st_mtime, reverse=True)[:64]
            for path in paths:
                try:
                    size = path.stat().st_size
                    offset = offsets.get(path, 0)
                    if size < offset:
                        offset = 0
                        fragments.pop(path, None)
                    with path.open('rb') as stream:
                        stream.seek(offset)
                        chunk = stream.read(256 * 1024)
                        offsets[path] = stream.tell()
                    if chunk:
                        data = fragments.pop(path, b'') + chunk
                        lines = data.split(b'\n')
                        fragments[path] = lines.pop()[-16384:]
                        for line in lines:
                            code = error_code(line.decode('utf-8', errors='replace'))
                            if code:
                                pending[path] = (code, time.monotonic() + 5)
                except OSError:
                    continue
            for path, (code, deadline) in list(pending.items()):
                pids = api.close_owner(path, dry_run)
                if pids:
                    with events.open('a', encoding='utf-8') as stream:
                        stream.write(f'{time.strftime("%Y-%m-%d %H:%M:%S")} code={code} pids={pids} dry_run={dry_run}\n')
                if pids or time.monotonic() > deadline:
                    del pending[path]
            time.sleep(0.5)
    finally:
        api.kernel.CloseHandle(mutex)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--dry-run', action='store_true')
    run(parser.parse_args().dry_run)
