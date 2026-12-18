"""Leak stress: runs bench/LeakStress.p for N iterations against the local test server and reports the
OpenEdge process's peak committed memory. A leak shows up as peak growing with N; it must stay flat.

Usage (from the repo root):  python bench/peak-memory.py 3   ;  python bench/peak-memory.py 36 ...
"""
import subprocess, sys, time, os, ctypes, tempfile
from ctypes import wintypes
class PMC(ctypes.Structure):
    _fields_=[("cb",wintypes.DWORD),("PageFaultCount",wintypes.DWORD),("PeakWorkingSetSize",ctypes.c_size_t),("WorkingSetSize",ctypes.c_size_t),("QuotaPeakPagedPoolUsage",ctypes.c_size_t),("QuotaPagedPoolUsage",ctypes.c_size_t),("QuotaPeakNonPagedPoolUsage",ctypes.c_size_t),("QuotaNonPagedPoolUsage",ctypes.c_size_t),("PagefileUsage",ctypes.c_size_t),("PeakPagefileUsage",ctypes.c_size_t)]
n=sys.argv[1]
srv=subprocess.Popen([sys.executable,"tests/server/server.py","8765"])
time.sleep(1)
env=dict(os.environ)
p=subprocess.Popen(["C:/Progress/OpenEdge/bin/_progres","-b","-q","-p","bench/LeakStress.p","-T",tempfile.gettempdir(),"-cpinternal","utf-8","-cpstream","utf-8","-param",n],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
k=ctypes.windll.kernel32
k.OpenProcess.restype=wintypes.HANDLE
h=k.OpenProcess(0x1000|0x0400|0x0010,False,p.pid)
peak=0;last=0
while p.poll() is None:
    m=PMC();m.cb=ctypes.sizeof(m)
    if ctypes.windll.psapi.GetProcessMemoryInfo(h,ctypes.byref(m),m.cb):
        peak=max(peak,m.PeakPagefileUsage); 
    time.sleep(0.05)
out=p.stdout.read().strip()
srv.terminate()
print(f"n={n} peak_commit_MB={peak/1e6:.0f} out={out[:120]}")
