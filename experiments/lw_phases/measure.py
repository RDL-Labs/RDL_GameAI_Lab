"""Run from repo root. Instrument only a temporary copy, single Julia thread."""
from pathlib import Path
import sys, hashlib, tempfile, shutil, subprocess, json

# First line inclusive. Keep mixed execution/learning separate.
cuts = [(740,'world'),(742,'setup'),(746,'world'),(747,'setup'),(912,'sense'),(935,'world'),(939,'sense'),
        (957,'world'),(981,'sense'),(1012,'feedback'),(1021,'world'),
        (1025,'sense'),(1120,'plan'),(1865,'mixed'),(1949,'action'),(2178,'outcome'),(2329,'mixed'),
        (2353,'world'),(2354,'physiology'),(2355,'feedback'),
        (2363,'audit'),(2371,'day_end'),(2457,None)]
names = list(dict.fromkeys(name for _,name in cuts[:-1]))
source = Path('src/lw/simulation/day.jl')
raw = source.read_bytes()
assert hashlib.sha1(b'blob %d\0'%len(raw)+raw).hexdigest() == '01becd508332618b755e504cbf36c3f4231de56d', 'review timing boundaries'
lines = raw.decode().splitlines(True)
for index,(line,name) in reversed(list(enumerate(cuts))):
    code = '        lw_stamp = time_ns()\n'
    if index:
        slot = names.index(cuts[index-1][1])+1
        code = f'        lw_next = time_ns(); lw_times[{slot}] += lw_next - lw_stamp; lw_stamp = lw_next\n'
    if line == 912:
        code += '        lw_counts[1] += length(thinking_ids); lw_counts[2] += length(IDS)\n'
    lines.insert(line-1,code)
lines.insert(738, '    lw_times=zeros(UInt64,'+str(len(names))+'); lw_counts=zeros(Int,2)\n')
lines.insert(2457+len(cuts)+1,'    println("PHASE_NS ",join(lw_times,",")," ",join(lw_counts,","))\n')
runner = """
include("integrations/lightweight_julia/run.jl")
for trial in 0:3
    GC.gc()
    println("TRIAL ",trial)
    native_main(["trial$trial","--days","1","--seed","20261005",ARGS...])
    flush(stdout)
    info = JSON3.read(read("trial$trial/summary.json",String)).measurement
    println("CALL ",info.call_seconds," GC ",info.gc_seconds," RSS ",info.process_peak_rss_bytes)
end
"""
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for folder in ('src','integrations','experiments','test'):
        (root/folder).symlink_to(Path(folder).resolve(),target_is_directory=True)
    (root/'src').unlink()
    shutil.copytree('src',root/'src')
    (root/'integrations').unlink()
    shutil.copytree('integrations/lightweight_julia',root/'integrations/lightweight_julia')
    (root/source).write_text(''.join(lines))
    (root/'measure.jl').write_text(runner)
    print('PHASE_ORDER',','.join(names),'thinking,total',flush=True)
    proc = subprocess.Popen(['julia','--threads=1','--startup-file=no','--project='+str(Path.cwd()),'measure.jl',*sys.argv[1:]],cwd=root,stdout=subprocess.PIPE,text=True)
    rows=[]
    for line in proc.stdout:
        if line.startswith('PHASE_NS '):
            row = list(map(int,line.split()[1].split(',')))
            rows.append(row)
            print(line.strip(),dict(zip(names,[round(x/1e6,3) for x in row])),flush=True)
        elif line.startswith(('TRIAL ','CALL ')):
            print(line.strip(),flush=True)
    assert proc.wait()==0 and len(rows)==4
    for trial in range(1,4):
        for file in ('spec.json','result.json'):
            assert json.loads((root/f'trial{trial}'/file).read_text())==json.loads((root/'trial0'/file).read_text()), file
    totals=list(map(sum,zip(*rows[1:])))
    print('MEASURED_PERCENT',dict(zip(names,[round(100*x/sum(totals),3) for x in totals])))
