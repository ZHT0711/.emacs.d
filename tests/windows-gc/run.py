import ctypes, ctypes.wintypes as w, json, os, pathlib, subprocess, time, sys, statistics, shutil, tempfile
if os.name != 'nt':
    raise SystemExit('Windows-only benchmark; Linux configuration is not touched')
probe_path=pathlib.Path(__file__).with_name('probe.el')
base=pathlib.Path(os.environ.get('NN_GC_OUTPUT_DIR') or tempfile.mkdtemp(prefix='emacs-win-gc-'))
base.mkdir(parents=True,exist_ok=True)
exe=os.environ.get('NN_EMACS_EXE') or shutil.which('emacs')
if not exe: raise SystemExit('Set NN_EMACS_EXE to your Windows emacs.exe')
print(f'Output: {base}',flush=True)
class Counters(ctypes.Structure):
    _fields_=[('cb',w.DWORD),('PageFaultCount',w.DWORD)]+[(n,ctypes.c_size_t) for n in ('PeakWorkingSetSize','WorkingSetSize','QuotaPeakPagedPoolUsage','QuotaPagedPoolUsage','QuotaPeakNonPagedPoolUsage','QuotaNonPagedPoolUsage','PagefileUsage','PeakPagefileUsage','PrivateUsage')]
psapi=ctypes.WinDLL('psapi');kernel=ctypes.WinDLL('kernel32')
psapi.GetProcessMemoryInfo.argtypes=[w.HANDLE,ctypes.POINTER(Counters),w.DWORD]
kernel.GetProcessTimes.argtypes=[w.HANDLE,ctypes.POINTER(w.FILETIME),ctypes.POINTER(w.FILETIME),ctypes.POINTER(w.FILETIME),ctypes.POINTER(w.FILETIME)]
def sample(process):
    count=Counters();count.cb=ctypes.sizeof(count)
    if not psapi.GetProcessMemoryInfo(int(process._handle),ctypes.byref(count),count.cb):return None
    times=[w.FILETIME() for _ in range(4)]
    if not kernel.GetProcessTimes(int(process._handle),*[ctypes.byref(x) for x in times]):return None
    cpu=sum((x.dwHighDateTime<<32)+x.dwLowDateTime for x in times[2:])/1e7
    return {'t':time.time(),'working_mib':count.WorkingSetSize/2**20,'private_mib':count.PrivateUsage/2**20,'cpu_seconds':cpu}
def percentile(data,p):
    data=sorted(data);return data[min(len(data)-1,int((len(data)-1)*p))]
def run(label,policy):
    root=base/label
    if root.exists():raise RuntimeError('Use unique run label')
    fixture=root/'fixtures';fixture.mkdir(parents=True)
    (fixture/'sample.el').write_text(';;; -*- lexical-binding: t -*-\n'+''.join(f'(defun nn-sample-{i} (value)\n  "Return a calculated result."\n  (+ value {i}))\n' for i in range(500)),encoding='utf-8')
    (fixture/'sample.ts').write_text(''.join(f'/** Check item {i}. */\nexport function item{i}(value: number): number {{ return value + {i}; }}\n' for i in range(500)),encoding='utf-8')
    (fixture/'sample.py').write_text(''.join(f'def item_{i}(value: int) -> int:\n    """Check a value."""\n    return value + {i}\n\n' for i in range(500)),encoding='utf-8')
    (fixture/'response.json').write_text(json.dumps({'items':[{'label':f'item{i}','kind':3,'detail':'(value: number) => number','insertText':f'item{i}(value)','documentation':'Calculate the item value.'} for i in range(1000)]}),encoding='utf-8')
    env=os.environ.copy();env.update(NN_GC_POLICY=policy,NN_BENCH_ROOT=str(root))
    start=time.monotonic();samples=[]
    with (root/'process.log').open('w') as log:
        process=subprocess.Popen([exe,'-Q','--load',str(probe_path)],env=env,stdout=log,stderr=subprocess.STDOUT)
        while process.poll() is None:
            if time.monotonic()-start>55:
                process.kill();raise RuntimeError(f'{label} exceeded 55 seconds; see {root}')
            point=sample(process)
            if point:samples.append(point)
            time.sleep(.02)
        code=process.wait()
    (root/'samples.json').write_text(json.dumps(samples,indent=2),encoding='utf-8')
    if code:raise RuntimeError(f'{label} failed ({code}); check {root}')
    phases={name:json.loads((root/f'{name}.json').read_text(encoding='utf-8')) for name in ['startup','loaded','edited','active','idle6','idle12']}
    final=phases['idle12'];metrics=final['metrics'];row={'label':label,'policy':policy}
    for name in ['startup','first-use','edit','completion-json']:
        items=[x for x in metrics if x['name']==name];timing=[x['seconds']*1000 for x in items]
        row[name]={'count':len(items),'total_ms':sum(timing),'p50_ms':statistics.median(timing),'p95_ms':percentile(timing,.95),'max_ms':max(timing),'gcs':sum(x['gcs'] for x in items),'gc_ms':sum(x['gc_seconds'] for x in items)*1000}
    for phase in ['startup','loaded','edited','active','idle6','idle12']:
        checkpoint=phases[phase];at=min(samples,key=lambda x:abs(x['t']-checkpoint['time']))
        row[phase+'_sample']={**at,'gcs':checkpoint['gcs'],'gc_ms':1000*checkpoint['gc_seconds'],'idle_seconds':checkpoint['idle_seconds']}
    row['peak_private_mib']=max(x['private_mib'] for x in samples)
    row['peak_working_mib']=max(x['working_mib'] for x in samples)
    row['idle_6_to_12_cpu_ms']=1000*(row['idle12_sample']['cpu_seconds']-row['idle6_sample']['cpu_seconds'])
    row['idle_gcs']=phases['idle12']['gcs']-phases['active']['gcs']
    row['compat_gc_calls']=final['compat_gc_calls']
    row['mps_committed_active_mib']=next(x[2] for x in phases['active']['igc'] if x[0]=='committed')/2**20
    row['mps_committed_idle_mib']=next(x[2] for x in final['igc'] if x[0]=='committed')/2**20
    row['mps_spare_idle_mib']=next(x[2] for x in final['igc'] if x[0]=='spare-committed')/2**20
    (root/'summary.json').write_text(json.dumps(row,indent=2),encoding='utf-8')
    print(json.dumps(row,ensure_ascii=False),flush=True)
for item in sys.argv[1:]:
    label,policy=item.split(':');run(label,policy)
