"""From root with Julia 1.13.1 on PATH. Temporary instrumentation only."""
import hashlib, json, shutil, subprocess, tempfile, sys
from pathlib import Path
from collections import Counter
out=Path(sys.argv[1]).resolve()
out.mkdir(exist_ok=False)
source=Path('src/lw/simulation/day.jl')
raw=source.read_bytes()
assert hashlib.sha1(b'blob %d\0'%len(raw)+raw).hexdigest()=='01becd508332618b755e504cbf36c3f4231de56d'
lines=raw.decode().splitlines(True)
def add(i,code):
    lines[i-1]=code+'\n'+lines[i-1]
add(739,'''    broad_actor=get(ENV,"LW_BROAD_ACTOR","all")
    role_data=Dict(a=>zeros(Int,6) for a in IDS)
    role_plan_ns=UInt64(0)
    role_loop_start=time_ns()''')
add(1120,'        role_plan_start=time_ns()')
add(1136,'            role_data[a][1]+=1')
add(1588,'''                            role_eligible=family=="food" && target===nothing && mb_maps[a]["routes"]["active"]===nothing
                            local_pick=role_eligible && broad_actor!="all" && a!=broad_actor
                            role_data[a][2]+=1
                            role_data[a][3]+=Int(role_eligible)
                            role_data[a][4]+=Int(local_pick)''')
for line in (1605,1625,1633):
    assert lines[line-1].strip().startswith("if ")
    lines[line-1]=lines[line-1].replace('if ','if !local_pick && ',1)
add(1709,'                            role_data[a][5]+=length(candidates)\n                            role_data[a][6]+=role_eligible ? length(candidates) : 0')
add(1865,'        role_plan_ns+=time_ns()-role_plan_start')
add(2458,'''    role_elapsed=time_ns()-role_loop_start
    println("ROLEDATA ",JSON3.write((loop_ns=role_elapsed,plan_ns=role_plan_ns,actors=role_data)))
    flush(stdout)''')
runner="""
include("integrations/lightweight_julia/run.jl")
function compare_roles()
    for (trial,wide) in enumerate(["all","npc_a","all","npc_a","npc_b","all","all","npc_c"])
        ENV["LW_BROAD_ACTOR"]=wide
        GC.gc()
        println("START ",trial," ",wide)
        flush(stdout)
        native_main(["run$trial","--days","1","--seed","20261005","--mb-simulation","on","--general-landmarks","on"])
        println("FINISH ",trial," ",wide)
        flush(stdout)
    end
end
compare_roles()
"""
with tempfile.TemporaryDirectory() as temp:
    root=Path(temp)
    for folder in ('src','integrations/lightweight_julia'):
        shutil.copytree(folder,root/folder)
    for folder in ('experiments','test'):
        (root/folder).symlink_to(Path(folder).resolve(),target_is_directory=True)
    (root/source).write_text(''.join(lines))
    (root/'bench.jl').write_text(runner)
    proc=subprocess.Popen(['julia','--threads=1','--startup-file=no','--project='+str(Path.cwd()),'bench.jl'],cwd=root,stdout=subprocess.PIPE,text=True)
    hashes={}
    records=[]
    for line in proc.stdout:
        if line.startswith(('START ','ROLEDATA ','FINISH ')): print(line.strip(),flush=True)
        if line.startswith('ROLEDATA '): record=json.loads(line.split(' ',1)[1])
        if not line.startswith('FINISH '): continue
        _,trial,wide=line.split()
        folder=root/('run'+trial)
        read=lambda name: json.loads((folder/(name+'.json')).read_text())
        summary=read('summary')
        result=read('result')
        digest=lambda x: hashlib.sha256(json.dumps(x,sort_keys=True).encode()).hexdigest()
        record.update(trial=int(trial),wide=wide,food=summary['food'],counts=result['counts'],measurement=summary['measurement'],spec=digest(read('spec')),digest=digest(result))
        record['agents']={k:{f:v[f] for f in ('inventory','stock','distance','position')} for k,v in summary['agents'].items()}
        records.append(record)
        (out/'runs.json').write_text(json.dumps(records,indent=2))
        print('FOOD',record['food']['consumed'],record['digest'][:10],flush=True)
    assert proc.wait()==0 and len(records)==8
    assert len(set(r['spec'] for r in records))==1
    for wide in ['all','npc_a']:
        assert len(set(r['digest'] for r in records if r['wide']==wide))==1
