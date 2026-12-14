import subprocess as sp,pathlib,sys,time,os
root=pathlib.Path(sys.argv[1]).resolve()
def state():
    s=pathlib.Path(os.environ["TMPDIR"])/"kwwk-computer-use-core"
    return {p.name:(p.stat().st_size,p.stat().st_mtime_ns) for p in s.glob('*')} if s.is_dir() else {}
before=state()
codes=[]
for app,flag in [('AXFixture',[]),('AXFixture',['secure']),('WebFixture',[])]:
    f=sp.Popen([root/app,*flag],stdout=sp.PIPE,text=True)
    try:
        meta=f.stdout.readline().split()
        assert len(meta)==3 and int(meta[0])==f.pid
        time.sleep(.75 if app=='WebFixture' else .55)
        print(app,flag,flush=True)
        codes.append(sp.run([root/'TypeXTests',*meta,*flag],timeout=12).returncode)
    finally:
        if f.poll() is None:f.terminate()
        f.wait(timeout=5)
print("snapshot store unchanged:",before==state(),"exit codes:",codes)
sys.exit(0 if all(code==0 for code in codes) and before==state() else 1)
